#!/usr/bin/env bash
# #422: a new user's first webmail login no longer times out. Nextcloud copies
# its starter files into the new account inside the login request (about
# 100 s on a live server); nginx now gives /nc/ 360 s instead of the 60 s
# default. Read-only.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_nginx || skip "hermes_nginx is not running"

vhost="$(docker exec hermes_nginx sh -c 'grep -l "location /nc/" /etc/nginx/sites-enabled/* /etc/nginx/conf.d/* 2>/dev/null | head -1')"
[[ -n "$vhost" ]] || { fail "no live nginx vhost with location /nc/"; done_check; }
block="$(docker exec hermes_nginx sh -c "sed -n '/location \/nc\/ {/,/^}/p' '$vhost'")"
for d in proxy_read_timeout proxy_send_timeout proxy_connect_timeout; do
    grep -q "$d 360" <<< "$block" && pass "live /nc/ location has $d 360" \
        || fail "live /nc/ location has no $d 360 ($vhost)"
done
grep -q 'first sign-in can take' config/hermes/var/www/html/users/2/preload_nc_login.cfm \
    && pass "webmail connecting page warns about a slow first sign-in" \
    || fail "webmail connecting page has no first sign-in note"
done_check
