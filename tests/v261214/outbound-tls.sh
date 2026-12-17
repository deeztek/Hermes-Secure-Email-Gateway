#!/usr/bin/env bash
# Outbound TLS follows SMTP TLS Mode; internal hops do not use it. Read-only.
source "$(dirname "$0")/../lib.sh"

level="$(docker exec hermes_postfix_dkim postconf -h smtp_tls_security_level)"
relay="$(db "SELECT enabled FROM parameters WHERE parameter='relayhost' AND child=2")"
if [[ "$relay" == "1" ]]; then
    echo "  relay host enabled: outbound TLS comes from the Relay Host page (now '$level')"
else
    stored="$(db "SELECT parameter FROM parameters WHERE parent_name='smtp_tls_security_level' AND child=1 AND enabled=1")"
    [[ "$level" == "$stored" ]] && pass "Postfix uses the stored outbound TLS level ('$stored')" || fail "Postfix has '$level', the database '$stored'"
    mode="$(db "SELECT parameter FROM parameters WHERE parent_name='smtpd_tls_security_level' AND child=1 AND enabled=1")"
    [[ -n "$level" || -z "$mode" ]] && pass "outbound TLS is not off while SMTP TLS Mode is '$mode'" || fail "outbound TLS is off, SMTP TLS Mode is '$mode'"
fi
n="$(db "SELECT COUNT(*) FROM parameters WHERE parent_name='smtp_tls_security_level' AND child=1 AND enabled=1")"
[[ "$n" =~ ^[01]$ ]] && pass "at most one outbound TLS row enabled" || fail "outbound TLS rows enabled: '$n'"
for s in amavis djigzo; do
    v="$(docker exec hermes_postfix_dkim postconf -P "$s/unix/smtp_tls_security_level" 2>/dev/null)"
    [[ "$v" == *"= none" ]] && pass "$s hop does not ask for TLS" || fail "$s hop: '$v'"
done
done_check
