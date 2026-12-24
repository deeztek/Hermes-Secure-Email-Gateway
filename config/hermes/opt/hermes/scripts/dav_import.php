<?php
/**
 * Hermes SEG - calendar and contact import for Mail Import (GitHub #418)
 *
 * Runs inside hermes_nextcloud as www-data, started by dav_import_run.sh.
 * Nothing here is meant to be run by hand, apart from the self-test.
 *
 *   php dav_import.php run <jobdir> <statusfile>
 *   php dav_import.php probe <jobdir>          (Test Connection, read-only)
 *   php dav_import.php selftest <nextcloud-user>
 *   php dav_import.php file                    (file or link import, #389)
 *   php dav_import.php dropselftest <nextcloud-user>   (its release test)
 *   php dav_import.php list <nextcloud-user>   (Outlook setup wizard, #417;
 *                                               JSON of the user's calendars
 *                                               and address books, read-only)
 *
 * WHAT IT DOES
 *
 * Reads every calendar and address book of one account on another
 * CalDAV / CardDAV server and copies them into the matching Nextcloud user:
 *
 * - Discovery is the standard one (RFC 6764, 4791, 6352): the given URL, or
 *   /.well-known/caldav|carddav on a bare host, then current-user-principal,
 *   then calendar-home-set / addressbook-home-set, then the collections there.
 *   Nothing is specific to one server product.
 * - Objects are fetched with one REPORT per collection. Anything the REPORT
 *   did not return (servers that support it only partly) is fetched with GET.
 * - Calendars go in through `occ calendar:import`, which skips an event whose
 *   UID is already in the calendar, so a re-run does not duplicate.
 * - Contacts go in through Nextcloud's own CardDAV backend (there is no occ
 *   command for it). createCard() refuses a UID that is already in the address
 *   book; that is counted as skipped.
 * - The source's default calendar goes into "personal" and its default address
 *   book into "contacts". Any other collection goes into one of the same name,
 *   created if missing.
 *
 * THE SOURCE PASSWORD is read from <jobdir>/pw (mode 600), never an argument.
 *
 * RESULT: <statusfile> gets key=value lines that schedule/mail_import.cfm
 * reads. A rejected login is an error ("auth"), never "0 imported, ok".
 */

declare(strict_types=1);

const NC_ROOT = '/var/www/html';
const UA = 'Hermes-SEG-DAV-Import/1.0';
const DEFAULT_CAL_NAMES = ['personal', 'default', 'calendar', 'home', 'events'];
const DEFAULT_AB_NAMES = ['personal', 'default', 'contacts', 'addressbook', 'card'];
const MAX_RESPONSE = 64 << 20;
// Hermes' own Docker network when the container's address cannot be read
// (docker-compose.yml, IPV4SUBNET default). See stackNetworks().
const DEFAULT_STACK_NET = '172.16.32.0';

final class DavAuthError extends RuntimeException {}
final class DavError extends RuntimeException {}

// ---------------------------------------------------------------------------
// HTTP
// ---------------------------------------------------------------------------

final class Dav {
    /** Origins ("scheme://host:port") requests may go to. See allow(). */
    private array $origins = [];
    /** A published link (#389): no login is sent, so a redirect may go to
        another server. The address check still applies to every hop. */
    private bool $anyOrigin = false;

    public function __construct(
        private string $user,
        private string $pass,
        private bool $verify,
        private int $timeout = 120,
    ) {}

    /**
     * Allow requests to the origin of $url. Called for the admin's DAV Server
     * URL and Contacts URL, and for the target of a /.well-known/ redirect.
     * Nothing else the source server names (other redirects, hrefs in its
     * answers) can take the import, or the DAV login, to another server.
     */
    public function allowAnyOrigin(): void {
        if ($this->user === '') {
            $this->anyOrigin = true;
        }
    }

    public function allow(string $url): void {
        if ($url !== '') {
            $this->origins[originOf($url)] = true;
        }
    }

    /**
     * One request. Redirects are followed by hand (curl drops a custom method
     * or the credentials on some of them), at most 5, never from https to
     * http. Every hop must stay on an allowed origin and on an address that
     * is not this stack's own (checkAddress). Returns [status, body, finalUrl].
     */
    public function request(string $method, string $url, ?string $body = null, ?string $depth = null): array {
        for ($hop = 0; $hop < 6; $hop++) {
            $origin = originOf($url);
            if (!$this->anyOrigin && !isset($this->origins[$origin])) {
                throw new DavError("The DAV server sent the import to another server ($origin). Only the server in the DAV Server URL and Contacts URL is used.");
            }
            $p = parse_url($url);
            $host = trim($p['host'], '[]');
            $port = (int)($p['port'] ?? (strtolower($p['scheme']) === 'https' ? 443 : 80));
            $ip = checkAddress($host);
            $ch = curl_init($url);
            $headers = ['User-Agent: ' . UA];
            if ($body !== null) {
                $headers[] = 'Content-Type: application/xml; charset=utf-8';
            }
            if ($depth !== null) {
                $headers[] = 'Depth: ' . $depth;
            }
            if ($this->user !== '') {
                curl_setopt_array($ch, [
                    CURLOPT_HTTPAUTH => CURLAUTH_BASIC,
                    CURLOPT_USERPWD => $this->user . ':' . $this->pass,
                ]);
            }
            curl_setopt_array($ch, [
                CURLOPT_CUSTOMREQUEST => $method,
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_HEADER => true,
                CURLOPT_FOLLOWLOCATION => false,
                CURLOPT_HTTPHEADER => $headers,
                CURLOPT_CONNECTTIMEOUT => 30,
                CURLOPT_TIMEOUT => $this->timeout,
                CURLOPT_SSL_VERIFYPEER => $this->verify,
                CURLOPT_SSL_VERIFYHOST => $this->verify ? 2 : 0,
                CURLOPT_PROTOCOLS => CURLPROTO_HTTP | CURLPROTO_HTTPS,
                // Connect to the address checkAddress() approved, so a second
                // DNS answer cannot point the request somewhere else.
                CURLOPT_RESOLVE => ["$host:$port:" . (str_contains($ip, ':') ? "[$ip]" : $ip)],
                // A source answer larger than MAX_RESPONSE is refused rather
                // than read into memory.
                CURLOPT_NOPROGRESS => false,
                CURLOPT_XFERINFOFUNCTION => fn($c, $dlTotal, $dlNow) => ($dlTotal > MAX_RESPONSE || $dlNow > MAX_RESPONSE) ? 1 : 0,
            ]);
            if ($body !== null) {
                curl_setopt($ch, CURLOPT_POSTFIELDS, $body);
            }
            $raw = curl_exec($ch);
            if ($raw === false) {
                $errno = curl_errno($ch);
                $err = curl_error($ch);
                if ($errno === CURLE_ABORTED_BY_CALLBACK) {
                    throw new DavError("The answer from $url is larger than " . (MAX_RESPONSE >> 20) . ' MB.');
                }
                throw new DavError("Could not connect to $url: $err");
            }
            $status = (int)curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
            $hsize = (int)curl_getinfo($ch, CURLINFO_HEADER_SIZE);
            // No curl_close(): a no-op since PHP 8.0, deprecated in 8.5
            // (Nextcloud 35), and its warning lands in the importer output.
            $head = substr($raw, 0, $hsize);
            $content = substr($raw, $hsize);

            if (in_array($status, [301, 302, 303, 307, 308], true)
                && preg_match('/^Location:\s*(\S+)/mi', $head, $m)) {
                $next = absUrl($url, trim($m[1]));
                if (str_starts_with($url, 'https:') && !str_starts_with($next, 'https:')) {
                    throw new DavError("Refusing a redirect from https to http ($next)");
                }
                // RFC 6764: /.well-known/caldav|carddav may point at another
                // server, which then becomes allowed. No other redirect can.
                if (str_starts_with((string)parse_url($url, PHP_URL_PATH), '/.well-known/')) {
                    $this->allow($next);
                }
                $url = $next;
                continue;
            }
            if ($status === 401) {
                throw new DavAuthError('The DAV server rejected the username or password.');
            }
            return [$status, $content, $url];
        }
        throw new DavError("Too many redirects from $url");
    }

    public function propfind(string $url, string $props, string $depth): array {
        $xml = '<?xml version="1.0" encoding="utf-8"?>'
            . '<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:card="urn:ietf:params:xml:ns:carddav">'
            . '<d:prop>' . $props . '</d:prop></d:propfind>';
        return $this->request('PROPFIND', $url, $xml, $depth);
    }
}

/** "scheme://host:port" of an http(s) URL; anything else is refused. */
function originOf(string $url): string {
    $p = parse_url($url);
    $scheme = strtolower((string)($p['scheme'] ?? ''));
    if (!is_array($p) || !isset($p['host']) || ($scheme !== 'http' && $scheme !== 'https')) {
        throw new DavError("Not an http or https URL: $url");
    }
    $port = (int)($p['port'] ?? ($scheme === 'https' ? 443 : 80));
    return $scheme . '://' . strtolower($p['host']) . ':' . $port;
}

/**
 * The /24 networks this container is on (Hermes' Docker network), from its
 * own addresses, plus the default one.
 */
function stackNetworks(): array {
    static $nets = null;
    if ($nets === null) {
        $nets = [DEFAULT_STACK_NET => true];
        foreach (@gethostbynamel((string)gethostname()) ?: [] as $own) {
            $nets[long2ip(ip2long($own) & 0xFFFFFF00)] = true;
        }
    }
    return array_keys($nets);
}

/** True for an address the importer must never connect to. */
function blockedAddress(string $ip): bool {
    $bin = @inet_pton($ip);
    if ($bin === false) {
        return true;
    }
    if (strlen($bin) === 16) {
        // IPv4-mapped: judge the IPv4 address.
        if (str_starts_with($bin, str_repeat("\0", 10) . "\xff\xff")) {
            return blockedAddress((string)inet_ntop(substr($bin, 12)));
        }
        $b0 = ord($bin[0]);
        return $bin === str_repeat("\0", 16)                 // ::
            || $bin === str_repeat("\0", 15) . "\1"          // ::1
            || ($b0 === 0xfe && (ord($bin[1]) & 0xc0) === 0x80) // fe80::/10 link-local
            || $b0 === 0xff;                                 // multicast
    }
    $n = ip2long($ip);
    $in = fn(string $net, int $bits) => ($n >> (32 - $bits)) === (ip2long($net) >> (32 - $bits));
    if ($in('0.0.0.0', 8) || $in('127.0.0.0', 8) || $in('169.254.0.0', 16)
        || $in('224.0.0.0', 4) || $in('255.255.255.255', 32)) {
        return true;
    }
    foreach (stackNetworks() as $net) {
        if ($in($net, 24)) {
            return true;
        }
    }
    return false;
}

/**
 * Resolve $host and refuse it if ANY of its addresses is loopback,
 * link-local (cloud metadata), multicast or on Hermes' own Docker network:
 * a source server must not be able to point the import at the containers
 * next to it. Private LAN ranges stay allowed, for on-premises servers.
 * Returns the address to connect to.
 */
function checkAddress(string $host): string {
    if (filter_var($host, FILTER_VALIDATE_IP)) {
        $ips = [$host];
    } else {
        $ips = [];
        foreach (@dns_get_record($host, DNS_A | DNS_AAAA) ?: [] as $r) {
            $ips[] = $r['ip'] ?? $r['ipv6'] ?? '';
        }
        foreach (@gethostbynamel($host) ?: [] as $ip) {
            $ips[] = $ip;
        }
        $ips = array_values(array_unique(array_filter($ips)));
    }
    if (!$ips) {
        throw new DavError("Could not resolve $host.");
    }
    foreach ($ips as $ip) {
        if (blockedAddress($ip)) {
            throw new DavError("$host resolves to $ip, an address the import does not connect to (this server, its containers, link-local or loopback).");
        }
    }
    // IPv4 first: the containers usually have no IPv6 route.
    usort($ips, fn($a, $b) => str_contains($a, ':') <=> str_contains($b, ':'));
    return $ips[0];
}

function absUrl(string $base, string $href): string {
    if (preg_match('#^https?://#i', $href)) {
        return $href;
    }
    $p = parse_url($base);
    $origin = $p['scheme'] . '://' . $p['host'] . (isset($p['port']) ? ':' . $p['port'] : '');
    if (str_starts_with($href, '/')) {
        return $origin . $href;
    }
    $dir = preg_replace('#/[^/]*$#', '/', $p['path'] ?? '/');
    return $origin . $dir . $href;
}

function samePath(string $a, string $b): bool {
    $pa = rtrim(rawurldecode((string)parse_url($a, PHP_URL_PATH)), '/');
    $pb = rtrim(rawurldecode((string)parse_url($b, PHP_URL_PATH)), '/');
    return $pa === $pb;
}

/** Parse a 207 multistatus into [[href, DOMXPath, DOMElement response], ...]. */
function multistatus(string $body): array {
    $doc = new DOMDocument();
    if ($body === '' || !@$doc->loadXML($body, LIBXML_NONET | LIBXML_COMPACT)) {
        return [];
    }
    $xp = new DOMXPath($doc);
    $xp->registerNamespace('d', 'DAV:');
    $xp->registerNamespace('c', 'urn:ietf:params:xml:ns:caldav');
    $xp->registerNamespace('card', 'urn:ietf:params:xml:ns:carddav');
    $out = [];
    foreach ($xp->query('/d:multistatus/d:response') as $resp) {
        $href = trim((string)$xp->evaluate('string(d:href)', $resp));
        if ($href !== '') {
            $out[] = [$href, $xp, $resp];
        }
    }
    return $out;
}

/** Text of a property in a 200 propstat of one response, or ''. */
function prop(DOMXPath $xp, DOMElement $resp, string $path): string {
    return trim((string)$xp->evaluate("string(d:propstat[contains(d:status,' 200')]/d:prop/$path)", $resp));
}

function hasNode(DOMXPath $xp, DOMElement $resp, string $path): bool {
    return $xp->query("d:propstat[contains(d:status,' 200')]/d:prop/$path", $resp)->length > 0;
}

// ---------------------------------------------------------------------------
// Discovery
// ---------------------------------------------------------------------------

/**
 * Collections the server generates for Nextcloud's own use: the birthday
 * calendar and the system and recently-contacted address books. Never shown,
 * never imported.
 */
function isSystem(string $url): bool {
    $base = basename(rtrim(rawurldecode((string)parse_url($url, PHP_URL_PATH)), '/'));
    return $base === 'contact_birthdays' || str_starts_with($base, 'z-server-generated--')
        || str_starts_with($base, 'z-app-generated--');
}

/**
 * True when the account can only read the collection (shared by someone
 * else, or built by the server). A server that does not report privileges
 * is trusted.
 */
function isReadOnly(DOMXPath $xp, DOMElement $resp): bool {
    if (!hasNode($xp, $resp, 'd:current-user-privilege-set/d:privilege')) {
        return false;
    }
    foreach (['all', 'write', 'write-content', 'bind'] as $priv) {
        if (hasNode($xp, $resp, "d:current-user-privilege-set/d:privilege/d:$priv")) {
            return false;
        }
    }
    return true;
}

/**
 * The key a collection is chosen by on the Mail Import form: its URL path,
 * every segment percent-encoded the same way whatever the server sent, so it
 * is plain ASCII and stable between runs.
 */
function collectionKey(string $url): string {
    $path = (string)parse_url($url, PHP_URL_PATH);
    $segments = array_map(fn($p) => rawurlencode(rawurldecode($p)), explode('/', $path));
    return rtrim(implode('/', $segments), '/') . '/';
}

/**
 * The admin's choices, from <jobdir>/selection: "+key" imports a collection,
 * "-key" skips it. A collection not listed gets its default.
 */
function readSelection(string $jobDir): array {
    $sel = [];
    $file = "$jobDir/selection";
    if (is_file($file)) {
        foreach (file($file, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
            $line = trim($line);
            if (strlen($line) > 1 && ($line[0] === '+' || $line[0] === '-')) {
                $sel[substr($line, 1)] = ($line[0] === '+');
            }
        }
    }
    return $sel;
}

/** Collections the admin wants, or by default all but the ones marked off. */
function selected(array $collections, array $sel): array {
    return array_values(array_filter($collections,
        fn($c) => $sel[$c['key']] ?? !$c['off']));
}

/**
 * Every calendar ($kind = 'caldav') or address book ('carddav') of the account.
 * Returns [['url' => ..., 'name' => display name, 'base' => last path segment,
 *           'key' => collectionKey(), 'off' => true if it starts unticked], ...].
 * Unticked by default: collections the account can only read, and directory
 * address books such as SOGo's "GAL <domain>" (the organisation's address
 * list, which SOGo reports as writable): a copy would go stale and every
 * migrated mailbox would get one.
 */
function discover(Dav $dav, string $start, string $kind): array {
    $isCal = ($kind === 'caldav');
    $homeProp = $isCal ? 'c:calendar-home-set' : 'card:addressbook-home-set';
    $typeNode = $isCal ? 'd:resourcetype/c:calendar' : 'd:resourcetype/card:addressbook';

    $candidates = [];
    $path = (string)parse_url($start, PHP_URL_PATH);
    if ($path === '' || $path === '/') {
        $candidates[] = rtrim($start, '/') . '/.well-known/' . $kind;
    }
    $candidates[] = $start;

    $home = null;
    $collections = [];
    foreach ($candidates as $url) {
        [$st, $body, $final] = $dav->propfind($url, "<d:current-user-principal/><d:resourcetype/><d:displayname/><$homeProp/>", '0');
        if ($st !== 207) {
            continue;
        }
        $rs = multistatus($body);
        if (!$rs) {
            continue;
        }
        [, $xp, $resp] = $rs[0];
        if (hasNode($xp, $resp, $typeNode)) {
            // The URL is itself a calendar or address book.
            $collections[] = ['url' => $final, 'name' => prop($xp, $resp, 'd:displayname'),
                'base' => basename(rtrim(rawurldecode((string)parse_url($final, PHP_URL_PATH)), '/')),
                'key' => collectionKey($final), 'off' => false];
            break;
        }
        $homeHref = prop($xp, $resp, "$homeProp/d:href");
        if ($homeHref === '') {
            $principal = prop($xp, $resp, 'd:current-user-principal/d:href');
            if ($principal !== '') {
                [$pst, $pbody, $pfinal] = $dav->propfind(absUrl($final, $principal), "<$homeProp/>", '0');
                if ($pst === 207 && ($prs = multistatus($pbody))) {
                    $homeHref = prop($prs[0][1], $prs[0][2], "$homeProp/d:href");
                    if ($homeHref !== '') {
                        $home = absUrl($pfinal, $homeHref);
                    }
                }
            }
        } else {
            $home = absUrl($final, $homeHref);
        }
        // No principal and no home set: treat the URL as the home itself.
        $home ??= $final;
        break;
    }

    if ($home !== null && !$collections) {
        [$st, $body, $final] = $dav->propfind($home, '<d:resourcetype/><d:displayname/><d:current-user-privilege-set/>', '1');
        if ($st !== 207) {
            throw new DavError(($isCal ? 'Calendar' : 'Address book') . " home $home answered HTTP $st.");
        }
        foreach (multistatus($body) as [$href, $xp, $resp]) {
            $url = absUrl($final, $href);
            if (samePath($url, $final) || !hasNode($xp, $resp, $typeNode) || isSystem($url)) {
                continue;
            }
            $name = prop($xp, $resp, 'd:displayname');
            $collections[] = [
                'url' => $url,
                'name' => $name,
                'base' => basename(rtrim(rawurldecode((string)parse_url($url, PHP_URL_PATH)), '/')),
                'key' => collectionKey($url),
                'off' => isReadOnly($xp, $resp) || (!$isCal && preg_match('/^GAL(\s|$)/i', trim($name)) === 1),
            ];
        }
    }
    return $collections;
}

/**
 * Every object in one collection, as raw iCalendar / vCard text keyed by href.
 * REPORT first; whatever it left out is fetched one by one.
 */
function fetchObjects(Dav $dav, string $collection, string $kind): array {
    $isCal = ($kind === 'caldav');
    $dataPath = $isCal ? 'c:calendar-data' : 'card:address-data';

    // What is there: every non-collection member.
    [$st, $body, $final] = $dav->propfind($collection, '<d:resourcetype/><d:getetag/>', '1');
    if ($st !== 207) {
        throw new DavError("Listing $collection answered HTTP $st.");
    }
    $members = [];
    foreach (multistatus($body) as [$href, $xp, $resp]) {
        $url = absUrl($final, $href);
        if (samePath($url, $final) || hasNode($xp, $resp, 'd:resourcetype/d:collection')) {
            continue;
        }
        $members[$url] = true;
    }
    if (!$members) {
        return [];
    }

    $objects = [];
    $report = $isCal
        ? '<?xml version="1.0" encoding="utf-8"?><c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
          . '<d:prop><d:getetag/><c:calendar-data/></d:prop><c:filter><c:comp-filter name="VCALENDAR"/></c:filter></c:calendar-query>'
        : '<?xml version="1.0" encoding="utf-8"?><card:addressbook-query xmlns:d="DAV:" xmlns:card="urn:ietf:params:xml:ns:carddav">'
          . '<d:prop><d:getetag/><card:address-data/></d:prop></card:addressbook-query>';
    try {
        [$rst, $rbody, $rfinal] = $dav->request('REPORT', $final, $report, '1');
        if ($rst === 207) {
            foreach (multistatus($rbody) as [$href, $xp, $resp]) {
                $data = prop($xp, $resp, $dataPath);
                if ($data !== '') {
                    $objects[absUrl($rfinal, $href)] = $data;
                }
            }
        }
    } catch (DavAuthError $e) {
        throw $e;
    } catch (Throwable) {
        // Fall through to GET.
    }

    foreach (array_keys($members) as $url) {
        if (isset($objects[$url])) {
            continue;
        }
        [$gst, $gbody] = $dav->request('GET', $url);
        if ($gst === 200 && $gbody !== '') {
            $objects[$url] = $gbody;
        }
    }
    return $objects;
}

// ---------------------------------------------------------------------------
// Nextcloud side
// ---------------------------------------------------------------------------

function bootNextcloud(): void {
    chdir(NC_ROOT);
    require_once NC_ROOT . '/lib/base.php';
    \OC_App::loadApp('dav');
}

function slug(string $name, string $fallback): string {
    $s = strtolower(trim(preg_replace('/[^A-Za-z0-9]+/', '-', $name) ?? '', '-'));
    $s = substr($s, 0, 60);
    return $s !== '' ? $s : $fallback;
}

/** Target calendar URI for one source calendar; created if missing. */
function ensureCalendar(string $user, string $uri, string $display): void {
    $backend = \OCP\Server::get(\OCA\DAV\CalDAV\CalDavBackend::class);
    $principal = 'principals/users/' . $user;
    if ($backend->getCalendarByUri($principal, $uri) === null) {
        $backend->createCalendar($principal, $uri, ['{DAV:}displayname' => $display]);
    }
}

/** Target address book id; created if missing. */
function ensureAddressBook(string $user, string $uri, string $display): int {
    $backend = \OCP\Server::get(\OCA\DAV\CardDAV\CardDavBackend::class);
    $principal = 'principals/users/' . $user;
    $ab = $backend->getAddressBooksByUri($principal, $uri);
    if ($ab === null) {
        $backend->createAddressBook($principal, $uri, ['{DAV:}displayname' => $display]);
        $ab = $backend->getAddressBooksByUri($principal, $uri);
    }
    if ($ab === null) {
        throw new DavError("Could not create the address book $uri.");
    }
    return (int)$ab['id'];
}

/**
 * Import iCalendar objects into one Nextcloud calendar through occ.
 * Returns [created, skipped, failed].
 */
function importEvents(string $user, string $uri, array $objects, string $workDir): array {
    $merged = new \Sabre\VObject\Component\VCalendar();
    $merged->PRODID = '-//Hermes SEG//DAV Import//EN';
    $zones = [];
    $failed = 0;
    $count = 0;
    foreach ($objects as $key => $text) {
        try {
            $cal = \Sabre\VObject\Reader::read($text, \Sabre\VObject\Reader::OPTION_FORGIVING);
        } catch (Throwable) {
            $failed++;
            continue;
        }
        foreach ($cal->children() as $child) {
            if (!$child instanceof \Sabre\VObject\Component) {
                continue;
            }
            if ($child->name === 'VTIMEZONE') {
                $tzid = (string)$child->TZID;
                if ($tzid !== '' && !isset($zones[$tzid])) {
                    $zones[$tzid] = true;
                    $merged->add(clone $child);
                }
                continue;
            }
            if (!in_array($child->name, ['VEVENT', 'VTODO', 'VJOURNAL'], true)) {
                continue;
            }
            $copy = clone $child;
            if (!isset($copy->UID) || trim((string)$copy->UID) === '') {
                // A stable UID, so a re-run recognises the same object.
                $copy->UID = 'hermes-import-' . sha1($user . '|' . $key);
            }
            $merged->add($copy);
            $count++;
        }
    }
    if ($count === 0) {
        return [0, 0, $failed];
    }

    $file = $workDir . '/cal-' . sha1($uri) . '.ics';
    file_put_contents($file, $merged->serialize());
    $cmd = ['php', NC_ROOT . '/occ', 'calendar:import', $user, $uri, $file, '--errors=0', '--validation=1', '--no-interaction'];
    $proc = proc_open($cmd, [1 => ['pipe', 'w'], 2 => ['pipe', 'w']], $pipes, NC_ROOT);
    if (!is_resource($proc)) {
        throw new DavError('Could not run occ calendar:import.');
    }
    $out = stream_get_contents($pipes[1]) . stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $rc = proc_close($proc);
    @unlink($file);

    $num = fn(string $label) => preg_match('/Total ' . $label . ':\s*(\d+)/', $out, $m) ? (int)$m[1] : null;
    $created = $num('Created');
    $skipped = $num('Skipped');
    $errors = $num('Errors');
    if ($rc !== 0 || $created === null) {
        throw new DavError("occ calendar:import failed for $uri: " . substr(trim($out), -500));
    }
    return [$created + (int)$num('Updated'), (int)$skipped, (int)$errors + $failed];
}

/** Import vCards into one address book. Returns [created, skipped, failed]. */
function importCards(int $abId, string $user, array $objects): array {
    $backend = \OCP\Server::get(\OCA\DAV\CardDAV\CardDavBackend::class);
    $created = $skipped = $failed = 0;
    foreach ($objects as $key => $text) {
        try {
            $card = \Sabre\VObject\Reader::read($text, \Sabre\VObject\Reader::OPTION_FORGIVING);
            if (!$card instanceof \Sabre\VObject\Component\VCard) {
                $failed++;
                continue;
            }
            if (!isset($card->UID) || trim((string)$card->UID) === '') {
                $card->UID = 'hermes-import-' . sha1($user . '|' . $key);
            }
            $base = basename(rawurldecode((string)parse_url((string)$key, PHP_URL_PATH)));
            $cardUri = preg_match('/^[A-Za-z0-9._@+-]{1,200}\.vcf$/', $base)
                ? $base
                : sha1((string)$card->UID) . '.vcf';
            if ($backend->getCard($abId, $cardUri) !== false) {
                $skipped++;
                continue;
            }
            $backend->createCard($abId, $cardUri, $card->serialize(), true);
            $created++;
        } catch (\Sabre\DAV\Exception\BadRequest $e) {
            // createCard() refuses a UID the address book already holds.
            if (stripos($e->getMessage(), 'uid') !== false || stripos($e->getMessage(), 'already') !== false) {
                $skipped++;
            } else {
                $failed++;
            }
        } catch (Throwable) {
            $failed++;
        }
    }
    return [$created, $skipped, $failed];
}

function resolveUser(string $target): string {
    $um = \OCP\Server::get(\OCP\IUserManager::class);
    foreach ([$target, strtolower($target)] as $uid) {
        if ($um->userExists($uid)) {
            return $uid;
        }
    }
    throw new DavError("Nextcloud has no account $target. Turn Nextcloud on for this mailbox, sign in to webmail once, then try again.");
}

/**
 * Pick the Nextcloud target for each source collection: the default one goes
 * to $default, the rest to a slug of their name, never colliding with each
 * other or with $default.
 */
function mapCollections(array $collections, array $defaultNames, string $default): array {
    $map = [];
    $used = [$default => true];
    $defaultTaken = false;
    if (count($collections) === 1) {
        return [[$collections[0], $default, $collections[0]['name'] ?: $default]];
    }
    foreach ($collections as $c) {
        if (!$defaultTaken && in_array(strtolower($c['base']), $defaultNames, true)) {
            $map[] = [$c, $default, $c['name'] ?: $default];
            $defaultTaken = true;
            continue;
        }
        $uri = slug($c['name'] !== '' ? $c['name'] : $c['base'], 'imported');
        $n = 2;
        $try = $uri;
        while (isset($used[$try])) {
            $try = $uri . '-' . $n++;
        }
        $used[$try] = true;
        $map[] = [$c, $try, $c['name'] !== '' ? $c['name'] : $c['base']];
    }
    return $map;
}

// ---------------------------------------------------------------------------
// Entry points
// ---------------------------------------------------------------------------

function writeStatus(string $path, array $values): void {
    $lines = '';
    foreach ($values as $k => $v) {
        $lines .= $k . '=' . str_replace(["\r", "\n"], ' ', (string)$v) . "\n";
    }
    file_put_contents($path . '.tmp', $lines);
    chmod($path . '.tmp', 0644);
    rename($path . '.tmp', $path);
}

function runJob(string $jobDir, string $statusPath): int {
    $read = fn(string $f) => is_file("$jobDir/$f") ? trim((string)file_get_contents("$jobDir/$f")) : '';
    $res = [
        'exit' => 1, 'reason' => '',
        'calendars' => 0, 'events_created' => 0, 'events_skipped' => 0, 'events_failed' => 0,
        'addressbooks' => 0, 'contacts_created' => 0, 'contacts_skipped' => 0, 'contacts_failed' => 0,
    ];
    try {
        $calUrl = $read('caldav_url');
        $cardUrl = $read('carddav_url') ?: $calUrl;
        $target = $read('target');
        $dav = new Dav($read('user'), (string)file_get_contents("$jobDir/pw"), $read('verify') !== 'no');
        $dav->allow($calUrl);
        $dav->allow($cardUrl);

        $sel = readSelection($jobDir);

        bootNextcloud();
        $user = resolveUser($target);

        $allCalendars = discover($dav, $calUrl, 'caldav');
        $calendars = selected($allCalendars, $sel);
        $res['calendars'] = count($calendars);
        foreach (mapCollections($calendars, DEFAULT_CAL_NAMES, 'personal') as [$src, $uri, $display]) {
            ensureCalendar($user, $uri, $display);
            [$c, $s, $f] = importEvents($user, $uri, fetchObjects($dav, $src['url'], 'caldav'), $jobDir);
            $res['events_created'] += $c;
            $res['events_skipped'] += $s;
            $res['events_failed'] += $f;
        }

        $allBooks = discover($dav, $cardUrl, 'carddav');
        $books = selected($allBooks, $sel);
        $res['addressbooks'] = count($books);
        foreach (mapCollections($books, DEFAULT_AB_NAMES, 'contacts') as [$src, $uri, $display]) {
            $abId = ensureAddressBook($user, $uri, $display);
            [$c, $s, $f] = importCards($abId, $user, fetchObjects($dav, $src['url'], 'carddav'));
            $res['contacts_created'] += $c;
            $res['contacts_skipped'] += $s;
            $res['contacts_failed'] += $f;
        }

        if (!$allCalendars && !$allBooks) {
            $res['exit'] = 3;
            $res['reason'] = 'No calendars or address books were found at the DAV URL. Check the URL.';
        } else {
            // All of them unticked is a choice, not a failure.
            $res['exit'] = 0;
        }
    } catch (DavAuthError $e) {
        $res['exit'] = 2;
        $res['reason'] = $e->getMessage();
    } catch (Throwable $e) {
        $res['exit'] = 1;
        $res['reason'] = substr($e->getMessage(), 0, 1000);
    }
    writeStatus($statusPath, $res);
    return 0;
}

/**
 * Test Connection on the Mail Import form: logs in, finds the calendars and
 * address books, and checks the Nextcloud account exists. Reads and writes
 * nothing else. Prints key=value lines; exit codes as in runJob().
 * "collections" is a JSON array for the form's checklist:
 *   [{"kind": "calendar"|"addressbook", "key": ..., "name": ...,
 *     "default": true|false, "on": true|false}, ...]
 * "default" is what an untouched job does, "on" includes the saved choices.
 */
function probeJob(string $jobDir): int {
    $read = fn(string $f) => is_file("$jobDir/$f") ? trim((string)file_get_contents("$jobDir/$f")) : '';
    $res = ['exit' => 1, 'reason' => '', 'calendars' => 0, 'addressbooks' => 0, 'collections' => '[]'];
    try {
        $calUrl = $read('caldav_url');
        $cardUrl = $read('carddav_url') ?: $calUrl;
        $dav = new Dav($read('user'), (string)file_get_contents("$jobDir/pw"), $read('verify') !== 'no', 20);
        $dav->allow($calUrl);
        $dav->allow($cardUrl);
        $sel = readSelection($jobDir);

        bootNextcloud();
        resolveUser($read('target'));

        $list = [];
        foreach (['calendar' => discover($dav, $calUrl, 'caldav'), 'addressbook' => discover($dav, $cardUrl, 'carddav')] as $kind => $found) {
            foreach ($found as $c) {
                $list[] = [
                    'kind' => $kind,
                    'key' => $c['key'],
                    'name' => mb_substr($c['name'] !== '' ? $c['name'] : $c['base'], 0, 200),
                    'default' => !$c['off'],
                    'on' => $sel[$c['key']] ?? !$c['off'],
                ];
            }
            $res[$kind === 'calendar' ? 'calendars' : 'addressbooks'] = count($found);
        }
        $res['collections'] = json_encode(array_slice($list, 0, 200), JSON_UNESCAPED_SLASHES | JSON_INVALID_UTF8_SUBSTITUTE);
        if (!$list) {
            $res['exit'] = 3;
            $res['reason'] = 'No calendars or address books were found at the DAV URL. Check the URL.';
        } else {
            $res['exit'] = 0;
        }
    } catch (DavAuthError $e) {
        $res['exit'] = 2;
        $res['reason'] = $e->getMessage();
    } catch (Throwable $e) {
        $res['reason'] = substr($e->getMessage(), 0, 1000);
    }
    foreach ($res as $k => $v) {
        echo $k, '=', str_replace(["\r", "\n"], ' ', (string)$v), "\n";
    }
    return 0;
}

/**
 * Release test (tests/v261130/dav-import.sh): one event and one contact into a
 * throwaway calendar and address book, twice. The first pass must create, the
 * second must skip. Proves the parts that depend on Nextcloud internals.
 */
function selfTest(string $target): int {
    bootNextcloud();
    $user = resolveUser($target);
    $uid = 'hermes-selftest-' . bin2hex(random_bytes(6));
    $calUri = 'hermes-dav-selftest';
    $abUri = 'hermes-dav-selftest';
    $work = sys_get_temp_dir() . '/hermes-dav-selftest-' . getmypid();
    @mkdir($work, 0700);
    $ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Hermes//Selftest//EN\r\nBEGIN:VEVENT\r\nUID:$uid\r\n"
        . "DTSTAMP:20260101T000000Z\r\nDTSTART:20260102T100000Z\r\nDTEND:20260102T110000Z\r\nSUMMARY:Hermes self-test\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
    $vcf = "BEGIN:VCARD\r\nVERSION:3.0\r\nUID:$uid\r\nFN:Hermes Selftest\r\nEMAIL:selftest@domain.tld\r\nEND:VCARD\r\n";

    $ok = true;
    $calBackend = \OCP\Server::get(\OCA\DAV\CalDAV\CalDavBackend::class);
    $cardBackend = \OCP\Server::get(\OCA\DAV\CardDAV\CardDavBackend::class);
    try {
        ensureCalendar($user, $calUri, 'Hermes self-test');
        $abId = ensureAddressBook($user, $abUri, 'Hermes self-test');
        $first = [importEvents($user, $calUri, ['a' => $ics], $work), importCards($abId, $user, ['/x/' . $uid . '.vcf' => $vcf])];
        $second = [importEvents($user, $calUri, ['a' => $ics], $work), importCards($abId, $user, ['/x/' . $uid . '.vcf' => $vcf])];
        echo 'events first=' . implode('/', $first[0]) . ' second=' . implode('/', $second[0]) . "\n";
        echo 'contacts first=' . implode('/', $first[1]) . ' second=' . implode('/', $second[1]) . "\n";
        $ok = $first[0] === [1, 0, 0] && $second[0] === [0, 1, 0] && $first[1] === [1, 0, 0] && $second[1] === [0, 1, 0];
    } catch (Throwable $e) {
        echo 'error: ' . $e->getMessage() . "\n";
        $ok = false;
    } finally {
        $principal = 'principals/users/' . $user;
        if ($cal = $calBackend->getCalendarByUri($principal, $calUri)) {
            $calBackend->deleteCalendar($cal['id'], true);
        }
        if ($ab = $cardBackend->getAddressBooksByUri($principal, $abUri)) {
            $cardBackend->deleteAddressBook($ab['id']);
        }
        @rmdir($work);
    }
    echo $ok ? "SELFTEST_OK\n" : "SELFTEST_FAIL\n";
    return $ok ? 0 : 1;
}

/**
 * File or link import (#389), from Mail Import's Import Calendar or Contacts
 * dialog. Reads the job from stdin: KEY=VALUE lines, an empty line, then the
 * uploaded file (nothing for a link).
 *
 *   KIND=calendar|contacts   TARGET=<mailbox>   COLL=<name, empty = default>
 *   URL=<published ICS link> (calendar only; the body is then empty)
 *
 * Into the default calendar ("personal") or address book ("contacts"), or one
 * named COLL, created if missing. Items without a UID get one made from their
 * content, so importing the same file again skips them like the rest.
 * Prints key=value lines: exit (0 ok, 1 error, 3 nothing found), reason,
 * created, skipped, failed.
 */
const FILE_MAX = 20 << 20;

function stableUid(string $user, \Sabre\VObject\Component $item): string {
    $copy = clone $item;
    // Exports rewrite DTSTAMP / REV every time; they are not the item.
    unset($copy->DTSTAMP, $copy->REV, $copy->{'LAST-MODIFIED'}, $copy->PRODID);
    return 'hermes-import-' . sha1($user . '|' . $copy->serialize());
}

/**
 * Exports from some address books (Google among them) put a raw line break
 * inside a value, so the next line ("and Mike") is neither a property nor a
 * folded continuation and the parser refuses the whole card. Join such a
 * line onto the one before it, with a space.
 */
function repairBrokenLines(string $text): string {
    $out = [];
    foreach (explode("\n", $text) as $line) {
        if ($out && $line !== '' && $line[0] !== ' ' && $line[0] !== "\t"
            && !preg_match('/^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)?[;:]/', $line)) {
            $out[count($out) - 1] .= ' ' . $line;
            continue;
        }
        $out[] = $line;
    }
    return implode("\n", $out);
}

/** Parse one vCard or iCalendar text; repaired once if it does not parse. */
function readObject(string $text): \Sabre\VObject\Document {
    try {
        return \Sabre\VObject\Reader::read($text, \Sabre\VObject\Reader::OPTION_FORGIVING);
    } catch (\Sabre\VObject\ParseException) {
        return \Sabre\VObject\Reader::read(repairBrokenLines($text), \Sabre\VObject\Reader::OPTION_FORGIVING);
    }
}

function fileJob(): int {
    $res = ['exit' => 1, 'reason' => '', 'created' => 0, 'skipped' => 0, 'failed' => 0];
    $work = '';
    try {
        $in = fopen('php://stdin', 'rb');
        $job = [];
        while (($line = fgets($in, 4096)) !== false) {
            $line = rtrim($line, "\r\n");
            if ($line === '') {
                break;
            }
            $eq = strpos($line, '=');
            if ($eq !== false) {
                $job[substr($line, 0, $eq)] = substr($line, $eq + 1);
            }
        }
        $body = (string)stream_get_contents($in, FILE_MAX + 1);
        fclose($in);

        $kind = $job['KIND'] ?? '';
        $url = $job['URL'] ?? '';
        $coll = trim($job['COLL'] ?? '');
        if (!in_array($kind, ['calendar', 'contacts'], true)) {
            throw new DavError('Unknown import type.');
        }
        if (mb_strlen($coll) > 100 || preg_match('/[\x00-\x1F\x7F]/', $coll)) {
            throw new DavError('The calendar or address book name is not valid.');
        }
        if ($url !== '') {
            if ($kind !== 'calendar' || !preg_match('#^https?://[^\s]{1,2000}$#i', $url)) {
                throw new DavError('The link must be an http or https address of a calendar.');
            }
            $dav = new Dav('', '', true, 300);
            $dav->allow($url);
            $dav->allowAnyOrigin();
            [$status, $body] = $dav->request('GET', $url);
            if ($status !== 200) {
                throw new DavError("The link answered with HTTP $status.");
            }
        }
        if (strlen($body) > FILE_MAX) {
            throw new DavError('The calendar or contacts data is larger than ' . (FILE_MAX >> 20) . ' MB.');
        }
        // A calendar's web page (a sharing link, a sign-in page) instead of
        // its iCal address: say so, rather than "not an iCalendar file".
        if ($url !== '' && preg_match('/^\s*(<!doctype\s+html|<html|<head|<\?xml[^>]*>\s*<html)/i', ltrim($body, "\xEF\xBB\xBF"))) {
            throw new DavError('The link opens a web page, not a calendar. Use the calendar\'s iCal address instead.'
                . ' In Google Calendar: Settings, Settings for my calendars, the calendar, Integrate calendar,'
                . ' then Secret address in iCal format (or Public address in iCal format for a public calendar).');
        }
        $marker = $kind === 'calendar' ? 'BEGIN:VCALENDAR' : 'BEGIN:VCARD';
        if (stripos(substr(ltrim($body, "\xEF\xBB\xBF \t\r\n"), 0, 64), $marker) !== 0) {
            throw new DavError($kind === 'calendar'
                ? 'This is not an iCalendar (.ics) file: it does not start with BEGIN:VCALENDAR.'
                : 'This is not a vCard (.vcf) file: it does not start with BEGIN:VCARD.');
        }

        // One line ending, so the repairs and the card split below see the
        // same lines as the parser.
        $body = str_replace(["\r\n", "\r"], "\n", ltrim($body, "\xEF\xBB\xBF"));

        bootNextcloud();
        $user = resolveUser($job['TARGET'] ?? '');

        if ($kind === 'calendar') {
            $uri = $coll === '' ? 'personal' : slug($coll, 'imported');
            try {
                $cal = readObject($body);
            } catch (\Sabre\VObject\ParseException $e) {
                throw new DavError('The calendar file could not be read: ' . $e->getMessage());
            }
            $items = 0;
            foreach ($cal->children() as $child) {
                if ($child instanceof \Sabre\VObject\Component
                    && in_array($child->name, ['VEVENT', 'VTODO', 'VJOURNAL'], true)) {
                    $items++;
                    if (!isset($child->UID) || trim((string)$child->UID) === '') {
                        $child->UID = stableUid($user, $child);
                    }
                }
            }
            if ($items === 0) {
                $res['exit'] = 3;
                $res['reason'] = 'The calendar holds no events or tasks.';
            } else {
                $work = sys_get_temp_dir() . '/hermes-file-import-' . bin2hex(random_bytes(8));
                mkdir($work, 0700);
                ensureCalendar($user, $uri, $coll === '' ? 'Personal' : $coll);
                [$res['created'], $res['skipped'], $res['failed']] = importEvents($user, $uri, ['file' => $cal->serialize()], $work);
                $res['exit'] = 0;
            }
        } else {
            $uri = $coll === '' ? 'contacts' : slug($coll, 'imported');
            $cards = [];
            $bad = 0;
            // Card by card, so one card the parser refuses does not stop the
            // rest of the file.
            preg_match_all('/^BEGIN:VCARD[ \t]*$.*?^END:VCARD[ \t]*$/ims', $body, $blocks);
            foreach ($blocks[0] as $block) {
                try {
                    $card = readObject($block . "\n");
                } catch (Throwable) {
                    $bad++;
                    continue;
                }
                if (!$card instanceof \Sabre\VObject\Component\VCard) {
                    $bad++;
                    continue;
                }
                if (!isset($card->UID) || trim((string)$card->UID) === '') {
                    $card->UID = stableUid($user, $card);
                }
                // importCards() names the card after the key's file name:
                // the same UID always lands on the same card.
                $cards['/import/' . sha1((string)$card->UID) . '.vcf'] = $card->serialize();
            }
            if (!$cards) {
                $res['exit'] = 3;
                $res['failed'] = $bad;
                $res['reason'] = $bad > 0
                    ? "None of the $bad contacts in the file could be read."
                    : 'The file holds no contacts.';
            } else {
                $abId = ensureAddressBook($user, $uri, $coll === '' ? 'Contacts' : $coll);
                [$res['created'], $res['skipped'], $res['failed']] = importCards($abId, $user, $cards);
                $res['failed'] += $bad;
                $res['exit'] = 0;
            }
        }
    } catch (Throwable $e) {
        $res['exit'] = 1;
        $res['reason'] = substr($e->getMessage(), 0, 1000);
    } finally {
        if ($work !== '') {
            @array_map('unlink', glob($work . '/*') ?: []);
            @rmdir($work);
        }
    }
    foreach ($res as $k => $v) {
        echo $k, '=', str_replace(["\r", "\n"], ' ', (string)$v), "\n";
    }
    return 0;
}

/**
 * Release test cleanup (tests/v261214/calendar-contacts-file-import.sh):
 * deletes the calendar and address book named hermes-file-selftest, and
 * nothing else.
 */
function dropFileSelftest(string $target): int {
    bootNextcloud();
    $principal = 'principals/users/' . resolveUser($target);
    $cal = \OCP\Server::get(\OCA\DAV\CalDAV\CalDavBackend::class);
    $card = \OCP\Server::get(\OCA\DAV\CardDAV\CardDavBackend::class);
    if ($c = $cal->getCalendarByUri($principal, 'hermes-file-selftest')) {
        $cal->deleteCalendar($c['id'], true);
    }
    if ($b = $card->getAddressBooksByUri($principal, 'hermes-file-selftest')) {
        $card->deleteAddressBook($b['id']);
    }
    echo "DROPPED\n";
    return 0;
}

/**
 * List a user's calendars and address books, own and shared, as JSON for
 * the Outlook setup wizard (#417): one CalDAV Synchronizer profile is
 * needed per entry. Read only.
 */
function listCollections(string $target): int {
    bootNextcloud();
    $principal = 'principals/users/' . resolveUser($target);
    $cal = \OCP\Server::get(\OCA\DAV\CalDAV\CalDavBackend::class);
    $card = \OCP\Server::get(\OCA\DAV\CardDAV\CardDavBackend::class);
    $ro = '{http://owncloud.org/ns}read-only';
    $owner = '{http://owncloud.org/ns}owner-principal';
    $out = ['calendars' => [], 'addressbooks' => []];
    $birthdayUri = defined('\\OCA\\DAV\\CalDAV\\BirthdayService::BIRTHDAY_CALENDAR_URI')
        ? \OCA\DAV\CalDAV\BirthdayService::BIRTHDAY_CALENDAR_URI : 'contact_birthdays';
    foreach ($cal->getCalendarsForUser($principal) as $c) {
        $components = [];
        $set = $c['{urn:ietf:params:xml:ns:caldav}supported-calendar-component-set'] ?? null;
        if (is_object($set) && method_exists($set, 'getValue')) {
            $components = array_values((array)$set->getValue());
        }
        $out['calendars'][] = [
            'name' => (string)($c['{DAV:}displayname'] ?? $c['uri']),
            'uri' => (string)$c['uri'],
            'shared' => isset($c[$owner]) && $c[$owner] !== $principal,
            // The birthday calendar is generated from contacts and is
            // read-only to every client through its ACL, not the flag.
            'readOnly' => !empty($c[$ro]) || $c['uri'] === $birthdayUri,
            'events' => $components === [] || in_array('VEVENT', $components, true),
            'tasks' => in_array('VTODO', $components, true),
        ];
    }
    foreach ($card->getAddressBooksForUser($principal) as $b) {
        $out['addressbooks'][] = [
            'name' => (string)($b['{DAV:}displayname'] ?? $b['uri']),
            'uri' => (string)$b['uri'],
            'shared' => isset($b[$owner]) && $b[$owner] !== $principal,
            'readOnly' => !empty($b[$ro]),
        ];
    }
    echo json_encode($out, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), "\n";
    return 0;
}

$mode = $argv[1] ?? '';
if ($mode === 'list' && isset($argv[2])) {
    try {
        exit(listCollections($argv[2]));
    } catch (\Throwable $e) {
        fwrite(STDERR, $e->getMessage() . "\n");
        exit(1);
    }
}
if ($mode === 'dropselftest' && isset($argv[2])) {
    exit(dropFileSelftest($argv[2]));
}
if ($mode === 'file') {
    exit(fileJob());
}
if ($mode === 'run' && isset($argv[2], $argv[3])) {
    exit(runJob($argv[2], $argv[3]));
}
if ($mode === 'probe' && isset($argv[2])) {
    exit(probeJob($argv[2]));
}
if ($mode === 'selftest' && isset($argv[2])) {
    exit(selfTest($argv[2]));
}
fwrite(STDERR, "usage: dav_import.php run <jobdir> <statusfile> | probe <jobdir> | selftest <nextcloud-user> | file | dropselftest <nextcloud-user> | list <nextcloud-user>\n");
exit(64);
