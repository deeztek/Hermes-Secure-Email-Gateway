#!/usr/bin/env bash
# The Docker network's gateway is not a trusted (relay) client.
# Docker's userland proxy hands connections it cannot NAT (IPv6 to the host is
# the usual case) to the container from the gateway address, which is inside
# Hermes' own subnet. mynetworks, Amavis' mynetworks and the body milter's
# trusted_networks must all exclude it ("!<gateway>" first, first match wins).
#   - the three lists start with !<gateway>
#   - a relay attempt from the gateway is refused: this host connects to the
#     published port 25 on 127.0.0.1, which Docker's proxy forwards from the
#     gateway. Nothing is sent: the session ends after RCPT TO.
# Read-only. Run after the console has regenerated the Postfix configuration
# (post_upgrade.cfm does it on every upgrade).
source "$(dirname "$0")/../lib.sh"

for c in hermes_postfix_dkim hermes_mail_filter hermes_body_milter; do
    docker ps --format '{{.Names}}' | grep -qx "$c" || skip "$c is not running"
done

gw="$(docker inspect hermes_postfix_dkim --format '{{range .NetworkSettings.Networks}}{{.Gateway}} {{end}}' | awk '{print $1}')"
[[ -n "$gw" ]] || skip "could not read the Docker network gateway"

mn="$(docker exec hermes_postfix_dkim postconf -h mynetworks 2>/dev/null)"
[[ "$mn" == "!$gw"* ]] && pass "Postfix mynetworks starts with !$gw" \
    || fail "Postfix mynetworks does not start with !$gw: ${mn:0:80}"

am="$(docker exec hermes_mail_filter sh -c 'grep -v "^[[:space:]]*$" /etc/amavis/mynetworks | head -1' 2>/dev/null)"
[[ "$am" == "!$gw" ]] && pass "Amavis mynetworks starts with !$gw" \
    || fail "Amavis mynetworks first entry is '${am:-empty}', expected !$gw"

bm="$(docker exec hermes_body_milter sh -c 'grep -v "^[[:space:]]*$" /etc/hermes/body_milter/trusted_networks | head -1' 2>/dev/null)"
[[ "$bm" == "!$gw" ]] && pass "body milter trusted_networks starts with !$gw" \
    || fail "body milter trusted_networks first entry is '${bm:-empty}', expected !$gw"

# SMTP from this host through the published port. Each step waits for the
# final line of the server's reply (code followed by a space).
reply() {
    local line
    while IFS= read -r -t 30 line <&3; do
        line="${line%$'\r'}"
        [[ "$line" =~ ^[0-9]{3}\  ]] && { echo "$line"; return 0; }
    done
    echo "timeout"
}
if ! exec 3<>/dev/tcp/127.0.0.1/25 2>/dev/null; then
    skip "port 25 is not published on 127.0.0.1 on this host"
fi
banner="$(reply)"
if [[ "$banner" != 220* ]]; then
    exec 3>&-
    skip "no SMTP banner on 127.0.0.1:25 (${banner})"
fi
printf 'EHLO gateway-test.invalid\r\n' >&3; reply >/dev/null
printf 'MAIL FROM:<gateway-test@example.com>\r\n' >&3; mail="$(reply)"
printf 'RCPT TO:<gateway-test@example.invalid>\r\n' >&3; rcpt="$(reply)"
printf 'QUIT\r\n' >&3; reply >/dev/null; exec 3>&-

if [[ "$rcpt" == 250* ]]; then
    fail "relay from the host (Docker gateway) to an outside address was ACCEPTED: $rcpt"
elif [[ "$rcpt" == *"Relay access denied"* ]]; then
    pass "relay from the host (Docker gateway) is refused: ${rcpt:0:70}"
elif [[ "$rcpt" == [45]* ]]; then
    fail "RCPT TO refused, but not as relaying (check by hand): ${rcpt:0:90}"
else
    fail "unexpected answer to RCPT TO (MAIL FROM said: ${mail:0:40}): ${rcpt:-none}"
fi
done_check
