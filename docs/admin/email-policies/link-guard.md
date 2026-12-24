# Link Guard

_Pro Edition feature._ Maps to **Email Policies > Link Guard** (`view_linkguard.cfm`, `inc/linkguard_write_and_reload.cfm`).

Link Guard provides **time-of-click protection** for inbound mail. Links in delivered messages are rewritten to point at a Hermes redirect endpoint. When a recipient clicks, Hermes checks the destination **at that moment** and allows it, shows a warning, or blocks it. This covers a link that is clean when the message arrives but is turned malicious hours or days later.

Protection travels with the link. It works in the inbox, after a forward to a colleague, or when the message is opened days later on a phone, because the check runs on click, not on delivery.

## Components

| Component | Role |
|---|---|
| **`hermes_body_milter`** | Rewrites inbound links when mail is received, and restores the original links on outbound replies and forwards. |
| **`hermes_linkguard`** | The check and redirect engine. Serves the public `/lg/` click endpoint, and a management interface that only the console can reach. |
| **`hermes_nginx`** | Passes `/lg/` from the public console host to the Link Guard container. |
| **Admin console** | The Link Guard page. On save, it pushes settings, scope, URL rules and keys to the engine. |

The public click endpoint cannot change settings or read keys, and the management interface is never reachable from the internet.

## Where it runs in the mail flow

Links are rewritten when inbound mail is received, before content filtering, by the same milter that adds disclaimers, signatures and banners. Hermes' own DKIM signature is added after that, so it covers the rewritten message the recipient gets. Inbound mail that arrives already DKIM-signed, S/MIME-signed or PGP-protected is **skipped**, so Link Guard never breaks an existing signature.

## What happens on a click

```
Recipient clicks rewritten link
        |
        v
https://<console-host>/lg/?t=<token>
        |
        |-- link invalid or expired --> block page
        v
   Link Guard checks the destination --> clean | suspicious | malicious
        |
        v
   action for that result:
     clean      --> straight to the real URL   (default)
     suspicious --> warning page; the user may continue
     malicious  --> block page
```

Every click is logged (recipient domain, host, result, what decided it, action taken, client address) for **Recent activity** on the Link Guard page.

## How a link is checked

Link Guard combines several sources. Your own rules always win:

| Source | Effect |
|---|---|
| **URL block rules** (yours) | Always blocked |
| **URL allow rules** (yours) | Always allowed; overrides everything below |
| **Phishing feeds** (URLhaus, OpenPhish) | Known bad URLs are blocked |
| **Built-in checks**, including the **Abused / redirector hosts** list | Links with signs of phishing get a warning |
| **Reputation services** (Google Web Risk, Google Safe Browsing, VirusTotal), optional | A URL the service flags is blocked, even one the built-in checks only warned about |
| **Follow redirects**, optional | Link Guard follows the link's redirects and checks where it really leads |

Results are cached for a while (see the cache settings), so popular links are not checked again on every click.

The built-in checks look for patterns phishing links commonly use. Which checks there are, and how they decide, is not documented publicly. Use **Check a URL** to see the result for a given link and what decided it.

Links that only warn are a judgement call, so the user sees the destination host on the warning page and can continue. To stop a warning for a site you trust, add an **allow** rule. To block a site outright, add a **block** rule.

## Results and actions

Each result maps to an action you choose:

| Result | Setting | Default action | What the user sees |
|---|---|---|---|
| clean | `action_clean` | `redirect` | Goes straight to the destination |
| suspicious | `action_suspicious` | `warn` | Warning page; may continue |
| malicious | `action_malicious` | `block` | Block page |

Available actions: `redirect` / `allow` (pass through), `warn` (warning page with continue), `block` (hard block, no continue), `block_override` (block page that allows an explicit continue).

**A hard `block` cannot be bypassed.** Continuing is checked again on the server, so only a `warn` result, or a `block_override` result, lets the user through.

## Abused / redirector hosts

Phishing is often hosted on, or bounced through, well-known services that anyone can use, such as cloud storage, free site hosting and tunnelling services. Their reputation is clean, so they pass a reputation check. Links to hosts on the **Abused / redirector hosts** list get a warning. The switch for it is `flag_cloud_storage` (on by default).

The list ships with a starting set of hosts and is yours to manage, on the **Abused / redirector hosts** card:

- **Add** any host (covers its subdomains) to react to a new abuse pattern immediately.
- **Remove** a host you don't want flagged (select it, then Delete). The starting set is only loaded when the list is empty, so your changes survive upgrades.
- Or keep the host and add an **allow** rule for your own use of it, for example your company's own storage bucket or remote-support instance. Allow rules win over the list.
- Each row's **Reason** is shown to users on the warning page. Rows without one show the general wording.

Changes on this card apply immediately; there is no separate Save. The `flag_cloud_storage` switch and the other settings take effect on **Save & reload settings**.

## Follow redirects

Off by default. When **Follow redirects** (`follow_redirects`) is on, Link Guard follows a link's redirects when it is clicked and checks the real destination, so a link on a trusted-looking host that redirects to a phishing site is caught. A link that only warned is blocked if its real destination turns out to be malicious.

This is the only part of Link Guard that connects to the link's site. It is limited to ordinary web addresses on the internet (it never connects to internal or private addresses), sends no cookies or credentials, and stops after `follow_max_hops` redirects (5 by default). Each uncached click that is followed takes a little longer. If the redirects cannot be followed, the link keeps the result it already had; a click is never blocked because following failed.

With Follow redirects off, Link Guard never connects to the link's site.

## Links stay valid for a set time

A rewritten link stays valid for `token_ttl_days` (90 days by default). After that, clicking it shows the block page with "This protected link is invalid or has expired."

The signing key for links can be rotated from the console. Rotation keeps the previous key working as well, so links already delivered keep working until they expire. When a Pro license lapses, Link Guard stops rewriting new mail, but the keys are kept, so delivered links keep working and a renewal carries on with the same key.

## Outbound link restoration

`restore_outbound` (default **on**) turns Link Guard links back into the original URLs on **outbound** mail. When a recipient replies to or forwards a protected message, the quoted history shows the real links again, not `/lg/?t=...` links, and Hermes redirect links don't leak to outside parties. (Microsoft 365 was checked and does not strip the links on manual replies, so restoration is the right default.)

## Settings reference

Settings live in the `parameters2` table under `module = 'linkguard'` (not `system_settings`). On save they are pushed to the engine.

| Setting | Default | Meaning |
|---|---|---|
| `enabled` | `0` | Master on/off for Link Guard |
| `redirect_base_url` | (console host) | Public base URL for `/lg/` links. Must be an `https://` address: a host name, an optional port and a path, for example `https://mail.domain.tld` |
| `action_clean` | `redirect` | Action for clean results |
| `action_suspicious` | `warn` | Action for suspicious results |
| `action_malicious` | `block` | Action for malicious results |
| `restore_outbound` | `1` | Restore original links on outbound replies and forwards |
| `token_ttl_days` | `90` | How long a rewritten link stays valid |
| `max_inline_url` | `4000` | Length limit used only when the link store is unavailable |
| `rate_limit_per_min` | `120` | Clicks per minute allowed from one address on `/lg/` |
| `flag_cloud_storage` | `1` | Warn on links to hosts on the Abused / redirector hosts list |
| `follow_redirects` | `0` | Follow a link's redirects at click time |
| `follow_max_hops` | `5` | Most redirects to follow when `follow_redirects` is on |
| `cache_ttl_clean_hours` | `24` | How long a clean result is cached |
| `cache_ttl_suspicious_hours` | `6` | How long a suspicious result is cached |
| `cache_ttl_malicious_hours` | `168` | How long a malicious result is cached |
| `feed_urlhaus_enabled` | `1` | Use the URLhaus feed (needs `urlhaus_auth_key`) |
| `urlhaus_auth_key` | empty | URLhaus (abuse.ch) Auth-Key, stored encrypted; without it the URLhaus feed is skipped |
| `feed_openphish_enabled` | `1` | Use the OpenPhish feed |
| `feed_refresh_minutes` | `60` | Feed refresh interval |
| `webrisk_enabled` / `webrisk_api_key` | `0` / empty | Google Web Risk lookups (optional key) |
| `gsb_enabled` / `gsb_api_key` | `0` / empty | Google Safe Browsing lookups (optional key) |
| `vt_enabled` / `vt_api_key` | `0` / empty | VirusTotal lookups (optional key) |
| `vt_block_engines` | `2` | VirusTotal engines that must flag a link before it is blocked (1 to 10). **Settings > VirusTotal > Engines to block** |
| `vt_below_threshold_warn` | `1` | A link flagged by at least one engine but fewer than `vt_block_engines` is treated as suspicious (warn) instead of clean. **Settings > VirusTotal > Warn on fewer hits** |
| `clicks_retention_days` | `90` | How long clicks are kept for Recent activity |

Three lists are managed on the page as well:

- **Protected recipient domains** (`linkguard_domains`): which recipient domains have their inbound links rewritten. A `_default` entry protects all domains. Only domains hosted on this gateway can be added.
- **URL allow / block rules** (`linkguard_url_rules`): your allow and block patterns, which win over everything else.
- **Abused / redirector hosts** (`linkguard_abused_hosts`): see [Abused / redirector hosts](#abused--redirector-hosts).

Notes on URL rules and abused hosts can be up to 255 characters and cannot contain `<` `>` `"` `` ` `` `$` `\` or line breaks. **Check a URL** and **Decode a link** need a full `http://` or `https://` URL of up to 2048 characters, without spaces.

## Reputation feeds and optional API lookups

- **URLhaus** and **OpenPhish** are downloaded every `feed_refresh_minutes` and matched against the exact URL, so a phishing URL on a shared host blocks only that URL, not the whole host. OpenPhish needs no key. **URLhaus needs a free Auth-Key** (see below); until one is entered, its row shows **needs Auth-Key** and the feed is skipped.

### Setting up URLhaus

abuse.ch, which runs URLhaus, retired its keyless downloads in 2026 (they answer `410 Gone`). The feed is still free but needs an Auth-Key:

1. Sign in at [auth.abuse.ch](https://auth.abuse.ch/). It only accepts an **X, Google, LinkedIn or GitHub** account; there is no email sign-up.
2. Create an Auth-Key there.
3. On **Email Policies > Link Guard**, in **Reputation sources**, click **Edit** on the URLhaus row, paste the key and save. Link Guard then downloads URLhaus' recent-URLs export (`https://urlhaus-api.abuse.ch/v2/files/exports/<key>/recent.csv`) and keeps the URLs marked online. Click **Refresh feeds now** to fetch it immediately.

The key is never shown in the feed status or logs. Link Guard's key is separate from the URLhaus key on [Malware Feeds](../04-content-checks/malware-feeds.md#urlhaus-auth-key) (ClamAV signatures); you can use the same key in both or create one for each.

- **Google Web Risk**, **Google Safe Browsing** and **VirusTotal** are off by default; enable each and supply an API key to add it. Results are cached per the cache settings to limit API calls.

### Setting up Google Web Risk, Google Safe Browsing and VirusTotal

**Important:** which keys you use is your decision, and following each provider's terms is your responsibility. Free tiers often exclude business use:

| Provider | Free tier | Business use | Terms |
|---|---|---|---|
| Google Web Risk | 100,000 lookups/month, then $0.50 per 1,000. Needs Google Cloud billing. | Google's option for commercial use | [Pricing](https://cloud.google.com/web-risk/pricing) |
| Google Safe Browsing | About 10,000 URLs/day | Non-commercial use only | [Safe Browsing](https://developers.google.com/safe-browsing/v4) |
| VirusTotal | 4/minute, 500/day | Free key is not for commercial products or business workflows | [Public vs Premium API](https://docs.virustotal.com/reference/public-vs-premium-api) |
| URLhaus (abuse.ch) | Free with an Auth-Key | Commercial use may need a paid subscription | [abuse.ch terms](https://abuse.ch/terms-of-use/) |

Web Risk is the recommended main check: it is built for lookups at click time, and its free limit suits most sites. VirusTotal's free limits are too low to be the main check on a busy site, but it works as a second opinion. Link Guard queries the enabled providers in this order: Web Risk, Safe Browsing, VirusTotal. For VirusTotal, **Settings > VirusTotal** sets how many engines must flag a link to block it (default 2) and whether fewer hits warn (default on). One engine flagging a legitimate tracking or marketing link is common, so lowering **Engines to block** to 1 blocks more good mail links.

All are **optional**: Link Guard works without them. Each sends the URL **as text** to the provider (the site itself is not contacted). Each is enabled the moment you save its key (no Save & Reload), and a malicious result **blocks even a link that would only have warned**.

**Where to enter keys:** Link Guard page, **Reputation sources**, the provider's **Edit key** button. Entering a key enables the provider; clearing it disables the provider and deletes the stored key.

**Check a key:** once a key is saved, click **Test** on the provider's row. Saving a key does not check it, and Link Guard skips a provider whose lookups fail rather than blocking mail, so a wrong key otherwise goes unnoticed. The test sends one request with the saved key (it counts against the provider's quota) and reports one of: the key works; the key was refused (wrong key, or for Google, the API is not enabled in the key's Google Cloud project); the key is over its quota; or the provider could not be reached.

**Google Web Risk (recommended):**

1. In the [Google Cloud Console](https://console.cloud.google.com/), create (or pick) a project, and make sure **billing** is enabled on it. Google requires this even if you stay inside the free tier.
2. **APIs & Services > Library**, search **"Web Risk API"**, then click **Enable**.
3. **APIs & Services > Credentials > Create credentials > API key**, and copy it.
4. Paste it into **Link Guard > Reputation sources > Google Web Risk > Edit**.
5. Click **Test** on the row. To avoid surprise charges, set a budget alert in Google Cloud.

**VirusTotal:**

1. Create a free account at [virustotal.com](https://www.virustotal.com/) and sign in.
2. Open your profile menu, **API key**, and copy it.
3. Paste it into **Link Guard > Reputation sources > VirusTotal > Edit key**.
4. **Quota:** the free Public API allows about 4 lookups a minute and 500 a day, and is for non-commercial use; busy or commercial sites need a paid Premium API key. The result cache is what keeps you under quota, which is why **Clear verdict cache** warns before checking everything again.

**Google Safe Browsing:**

1. In the [Google Cloud Console](https://console.cloud.google.com/), create (or pick) a project.
2. **APIs & Services > Library**, search **"Safe Browsing API"**, then click **Enable**.
3. **APIs & Services > Credentials > Create credentials > API key**, and copy it.
4. Paste it into **Link Guard > Reputation sources > Google Safe Browsing > Edit key**.
5. **Commercial use:** Google allows the Safe Browsing API for non-commercial use only. For commercial use, use **Google Web Risk** above.

**Privacy:** with any of these providers enabled, the clicked URL is sent to that provider's API for the lookup. Nothing else leaves Link Guard.

## Warning and block pages

The warning and block pages carry Hermes SEG branding (logo, a "Hermes SEG Link Guard" header and a link to hermesseg.io) rather than a generic browser error. The warning page shows the **destination host** so the user can judge the link before continuing.

## Reporting and diagnostics

The Link Guard page includes:

- **Check a URL**: enter any URL to see its current result, what decided it, and the destination host. It does not change the cache.
- **Decode a link**: paste a rewritten `/lg/` link to see the original URL, even an expired one.
- **Recent activity**: recent clicks (Time, Recipient domain, Host, Verdict, Decided by, Detail, Action). **Host** is the link's original host; **Detail** gives more about the result, for example the host a followed link really led to (host only, never the full URL).
- **Troubleshooting commands**: a collapsible card of `docker exec` one-liners for checking the scope map, the link store and the feeds.
- **Processing log**: whether links in a message were rewritten is in the body milter's lines (`linkguard: domain=... html_links=... text_links=...`), tagged with the message's queue ID and Message-ID. Open the message in **Message History** and click **Processing Log**. With **Detailed Message Processing Logging** on, a message whose links were not rewritten says why in general terms (Link Guard not set up, or off for the recipient domain); link addresses are never logged. See [System Logs](../01-system/system-logs.md#body-milter-lines-and-detailed-message-processing-logging).
- **Dashboard chart (Pro)**: the System Status dashboard has a Link Guard Activity card with clicks over time by result, and the number blocked, warned and continued after a warning. See [System Status](../01-system/system-status.md).
- **Clear verdict cache**: a button at the top of the page that empties the whole result cache, so every link is checked again on its next click. Its confirmation warns that this sends new lookups to the reputation services, which count against your quota. You rarely need it: any change on the Link Guard page already clears the cached results it affects, so the change applies on the next click.

## Deployment: in the stack or on a separate host

Link Guard runs **inside the Hermes SEG stack** by default (the `hermes_linkguard` service), or on a **separate host**. The nginx `/lg/` location is part of the vhost template and is applied by regenerating the vhosts (`schedule/regen_nginx_config.cfm`), not by editing a generated vhost by hand.

When Link Guard runs on a separate host, links are still rewritten. Mail flow does not depend on where the container runs or whether it is up.

## If something fails

Link Guard never stops mail:

- **Link Guard container down or unreachable:** links are still rewritten; links already delivered cannot be opened until the container is back, but **mail keeps flowing**.
- **Scope map empty** (for example after a Pro license lapse): no inbound links are rewritten, and mail flows unchanged. Saving Link Guard again fills the map.
- **A reputation service fails or times out:** that service is skipped for the click.

The worst outcome is a link that was not rewritten or not fully checked, never lost mail.

## Files and data locations

| Path | Container | Contents |
|---|---|---|
| `/etc/hermes/body_milter/linkguard/linkguard_by_recipient_domain` | body_milter | Scope map: protected recipient domains (`_default` = all) |
| `/var/lib/linkguard/url_map.db` | body_milter (writes) / linkguard (reads) | Rewritten link to original URL store, on the shared `linkguard_data` volume |

The milter notices changes to the scope map and uses them from the next message, so no milter reload is needed after a save.

## Related

- [Intrusion Prevention](../01-system/intrusion-prevention.md): the Link Guard jail bans addresses that keep requesting invalid links.
