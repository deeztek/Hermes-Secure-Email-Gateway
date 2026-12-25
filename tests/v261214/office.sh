#!/usr/bin/env bash
# Nextcloud Office (#423). Without Office: the console still works and the
# Office paths are not served. With Office on (scripts/office.sh enable):
# Collabora runs hardened, discovery answers through nginx, the Collabora
# admin console is refused, and richdocuments points at Collabora.
# Read-only: changes nothing.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

host="$(db "SELECT value2 FROM parameters2 WHERE module='console' AND parameter='console.host' LIMIT 1")"
[[ -n "$host" ]] || host="$(grep -E '^HERMES_HOSTNAME=' .env 2>/dev/null | tail -1 | cut -d= -f2- | tr -d '\r')"
[[ -n "$host" ]] || skip "console host unknown"

code() {
    curl -sk -o /dev/null -w '%{http_code}' --max-time 10 \
        --resolve "${host}:443:127.0.0.1" "https://${host}$1" 2>/dev/null || echo 000
}

grep -qF 'snippets/office*.conf' config/hermes/opt/hermes/templates/hermes-ssl.conf \
    && pass "console vhost template includes the Office paths" \
    || fail "templates/hermes-ssl.conf is missing the office*.conf include"
[[ "$(sed 's/\r$//' docker-compose.yml | grep -A3 '^  hermes_collabora:' | grep -c 'profiles: \["office"\]')" == 1 ]] \
    && pass "hermes_collabora is behind the office compose profile" \
    || fail "hermes_collabora is not behind profiles: [\"office\"]"

profiles=",$(grep -E '^COMPOSE_PROFILES=' .env 2>/dev/null | tail -1 | cut -d= -f2- | tr -d ' \r'),"
if [[ "$profiles" != *",office,"* ]]; then
    [[ "$(docker inspect -f '{{.State.Running}}' hermes_collabora 2>/dev/null)" != true ]] \
        && pass "Office is off and hermes_collabora is not running" \
        || fail "Office is off in .env but hermes_collabora is running"
    [[ ! -f config/nginx/etc/nginx/snippets/office.conf ]] \
        && pass "no Office paths in nginx" || fail "snippets/office.conf exists while Office is off"
    # With Office off the path falls through to "location /", which proxies to
    # Authelia and gets its portal page (200), so the status code says nothing.
    # What must not come back is Collabora's discovery XML.
    if curl -sk --max-time 10 --resolve "${host}:443:127.0.0.1" "https://${host}/hosting/discovery" 2>/dev/null \
            | grep -q 'wopi-discovery'; then
        fail "/hosting/discovery serves Collabora's discovery while Office is off"
    else
        pass "/hosting/discovery does not serve Collabora's discovery"
    fi
    done_check
fi

[[ "$(docker inspect -f '{{.State.Running}}' hermes_collabora 2>/dev/null)" == true ]] \
    || { fail "Office is on but hermes_collabora is not running"; done_check; }
pass "hermes_collabora is running"
[[ "$(docker inspect -f '{{json .HostConfig.CapDrop}}' hermes_collabora)" == *ALL* ]] \
    && pass "Collabora runs with all capabilities dropped" || fail "Collabora keeps capabilities"
[[ "$(docker inspect -f '{{.HostConfig.Privileged}}' hermes_collabora)" == false ]] \
    && pass "Collabora is not privileged" || fail "Collabora is privileged"
[[ -z "$(docker port hermes_collabora 2>/dev/null)" ]] \
    && pass "Collabora publishes no host ports" || fail "Collabora publishes host ports"

c="$(code /hosting/discovery)"
[[ "$c" == 200 ]] && pass "discovery answers through nginx" || fail "discovery through nginx: HTTP $c"
for p in /browser/dist/admin/admin.html /cool/adminws /cool/getMetrics; do
    c="$(code "$p")"
    [[ "$c" == 403 ]] && pass "$p refused from outside" || fail "$p: HTTP $c (403 expected)"
done
c="$(code /admin/)"
[[ "$c" != 000 && "$c" != 502 ]] && pass "console still answers (HTTP $c)" || fail "console: HTTP $c"

occ() { docker exec -u www-data hermes_nextcloud php /var/www/html/occ "$@" 2>/dev/null; }
occ app:list --output=json | grep -q '"enabled":{[^}]*"richdocuments"' \
    && pass "richdocuments is enabled" || fail "richdocuments is not enabled"
[[ "$(occ config:app:get richdocuments wopi_url)" == http://hermes_collabora:9980 ]] \
    && pass "wopi_url points at hermes_collabora" || fail "wopi_url: $(occ config:app:get richdocuments wopi_url)"
pub="$(occ config:app:get richdocuments public_wopi_url)"
[[ "${pub%/}" == "https://${host}" ]] && pass "public_wopi_url is https://${host}" \
    || fail "public_wopi_url: '$pub' (expected https://${host})"
done_check
