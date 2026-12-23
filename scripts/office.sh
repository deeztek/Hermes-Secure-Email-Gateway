#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# office.sh -- turn Nextcloud Office (Collabora Online) on or off (#423).
#
# Usage:
#   sudo ./scripts/office.sh                 interactive menu
#   sudo ./scripts/office.sh status          show the current state
#   sudo ./scripts/office.sh enable  [-y] [--accept-code-licence]
#                                            turn Office on; without a
#                                            terminal, --accept-code-licence
#                                            is required (see LICENCE below)
#   sudo ./scripts/office.sh disable [-y]    turn Office off
#   sudo ./scripts/office.sh reconfigure     re-apply the settings (run by
#                                            system_update_docker.sh, and
#                                            after changing the console host)
#
# What "on" means:
#   1. .env: COMPOSE_PROFILES includes "office", OFFICE_HOSTNAME is the
#      console host (read from the database).
#   2. The hermes_collabora container runs (collabora/code, Collabora's own
#      image; Hermes does not rebuild or redistribute it).
#   3. nginx serves the Office paths from snippets/office.conf.
#   4. Nextcloud's richdocuments app is enabled and points at Collabora.
#
# "off" reverses 1 to 4. Documents are never touched: they live in Nextcloud.
# Every step is idempotent, so enable, disable and reconfigure are safe to
# re-run.
#
# LICENCE: the default image, collabora/code, is Collabora Online
# Development Edition (CODE). It is not intended for production use. The
# licence is the operator's, not Hermes SEG's. For production, buy a
# Collabora subscription and set COLLABORAIMAGE and COLLABORAVERSION in
# .env to the image Collabora provides.
# enable shows this notice and requires typing "accept"; -y does not skip
# it, only --accept-code-licence does.
# ---------------------------------------------------------------------------
set -euo pipefail

# ---- Self-locate HERMES_ROOT (walk up to find docker-compose.yml) ----
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -z "${HERMES_ROOT:-}" ]]; then
    HERMES_ROOT="$SCRIPT_DIR"
    while [[ "$HERMES_ROOT" != "/" ]]; do
        [[ -f "$HERMES_ROOT/docker-compose.yml" ]] && break
        HERMES_ROOT="$(dirname "$HERMES_ROOT")"
    done
    if [[ "$HERMES_ROOT" == "/" ]]; then
        echo "Could not locate docker-compose.yml walking up from $SCRIPT_DIR" >&2
        exit 1
    fi
fi

ENV_FILE="${HERMES_ROOT}/.env"
NGINX_DIR="${HERMES_ROOT}/config/nginx/etc/nginx"
VHOST="${NGINX_DIR}/sites-available/hermes-ssl.conf"
SNIPPET="${NGINX_DIR}/snippets/office.conf"
SNIPPET_TEMPLATE="${HERMES_ROOT}/config/hermes/opt/hermes/templates/nginx-office.conf"
INCLUDE_LINE='        include /etc/nginx/snippets/office*.conf; # Nextcloud Office (#423), present only when scripts/office.sh turned it on'
INCLUDE_ANCHOR='include /etc/nginx/snippets/authelia.conf;'
WOPI_URL="http://hermes_collabora:9980"
MIN_FREE_MB=1536

ASSUME_YES=0
ACCEPT_LICENCE=0

if [[ -t 1 ]]; then
    GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; BOLD='\033[1m'; NC='\033[0m'
else
    GREEN=''; YELLOW=''; RED=''; BOLD=''; NC=''
fi
log()   { echo -e "${GREEN}==>${NC} $*"; }
warn()  { echo -e "${YELLOW}WARNING:${NC} $*" >&2; }
fatal() { echo -e "${RED}ERROR:${NC} $*" >&2; exit 1; }

confirm() {
    (( ASSUME_YES )) && return 0
    local ans
    read -r -p "$1 [y/N] " ans
    [[ "$ans" =~ ^[Yy]$ ]]
}

# ---------------------------------------------------------------------------
# .env helpers
# ---------------------------------------------------------------------------
env_get() {
    grep -E "^$1=" "$ENV_FILE" 2>/dev/null | tail -1 | cut -d= -f2- | tr -d '\r' || true
}

env_set() {
    local key="$1" val="$2"
    if grep -qE "^${key}=" "$ENV_FILE"; then
        sed -i "s|^${key}=.*|${key}=${val}|" "$ENV_FILE"
    else
        printf '%s=%s\n' "$key" "$val" >> "$ENV_FILE"
    fi
}

env_unset() {
    sed -i "/^$1=/d" "$ENV_FILE"
}

# COMPOSE_PROFILES is a comma-separated list. Add or remove "office" without
# touching any other profile an operator may have set.
profile_on() {
    local p
    p=",$(env_get COMPOSE_PROFILES | tr -d ' '),"
    [[ "$p" == *",office,"* ]]
}

profile_add() {
    local cur
    cur="$(env_get COMPOSE_PROFILES | tr -d ' ')"
    profile_on && return 0
    if [[ -z "$cur" ]]; then
        env_set COMPOSE_PROFILES office
    else
        env_set COMPOSE_PROFILES "${cur},office"
    fi
}

profile_remove() {
    local cur new
    cur="$(env_get COMPOSE_PROFILES | tr -d ' ')"
    new="$(echo ",${cur}," | sed 's/,office,/,/g; s/^,//; s/,$//')"
    if [[ -z "$new" ]]; then
        env_unset COMPOSE_PROFILES
    else
        env_set COMPOSE_PROFILES "$new"
    fi
}

backup_env() {
    local b
    b="${ENV_FILE}.pre-office-$(date +%Y%m%d%H%M%S)"
    cp -p "$ENV_FILE" "$b"
    log "Saved a copy of .env as ${b#${HERMES_ROOT}/}"
}

# ---------------------------------------------------------------------------
# Docker / database / Nextcloud helpers
# ---------------------------------------------------------------------------
running() {
    docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$1"
}

compose() {
    (cd "$HERMES_ROOT" && docker compose "$@")
}

# Admin DB access: socket first, then default client config, then the
# root password from the mounted secret (same order as system_update_docker.sh).
db_query() {
    local sql="$1"
    docker exec hermes_db_server mysql -u root -N -s hermes -e "$sql" 2>/dev/null && return 0
    docker exec hermes_db_server mysql -N -s hermes -e "$sql" 2>/dev/null && return 0
    docker exec hermes_db_server sh -c \
        'MYSQL_PWD=$(cat /run/secrets/MYSQL_ROOT_PASSWORD 2>/dev/null); export MYSQL_PWD; exec mysql -u root -N -s hermes -e "$1"' \
        _ "$sql" 2>/dev/null
}

# The console host is kept in the database (Console Settings), not in .env.
console_host() {
    local h=""
    if running hermes_db_server; then
        h="$(db_query "SELECT value2 FROM parameters2 WHERE module='console' AND parameter='console.host' LIMIT 1" | tr -d '\r' | head -1 || true)"
    fi
    if [[ -z "$h" ]]; then
        h="$(env_get HERMES_HOSTNAME)"
        [[ -n "$h" ]] && warn "Could not read the console host from the database; using HERMES_HOSTNAME from .env ($h)." >&2
    fi
    # A hostname only: letters, digits, dots and hyphens.
    [[ "$h" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] || return 1
    echo "$h"
}

occ() {
    docker exec -u www-data hermes_nextcloud php /var/www/html/occ "$@"
}

app_state() {
    # Prints enabled, disabled or missing.
    local out
    out="$(occ app:list --output=json 2>/dev/null || true)"
    if grep -q '"enabled":{[^}]*"richdocuments"' <<< "$out"; then
        echo enabled
    elif grep -q '"richdocuments"' <<< "$out"; then
        echo disabled
    else
        echo missing
    fi
}

# Nextcloud fetches discovery from Collabora over the internal network. This
# proves both that Collabora is up and that Nextcloud can reach it.
wait_for_collabora() {
    local i
    for i in $(seq 1 30); do
        if docker exec hermes_nextcloud php -r \
            'exit(@file_get_contents("http://hermes_collabora:9980/hosting/discovery") === false ? 1 : 0);' \
            >/dev/null 2>&1; then
            return 0
        fi
        read -r -t 3 < <(exec sleep 3) || true
    done
    return 1
}

# ---------------------------------------------------------------------------
# nginx
# ---------------------------------------------------------------------------
nginx_reload() {
    if ! running hermes_nginx; then
        warn "hermes_nginx is not running; the nginx change applies when it starts."
        return 0
    fi
    docker exec hermes_nginx nginx -t >/dev/null 2>&1 || return 1
    docker exec hermes_nginx nginx -s reload >/dev/null 2>&1 || return 1
}

# The console vhost must include snippets/office*.conf. New installs get the
# line from the template; older live configs get it added here, once.
ensure_include() {
    [[ -f "$VHOST" ]] || fatal "nginx console config not found: ${VHOST#${HERMES_ROOT}/}"
    grep -qF 'snippets/office*.conf' "$VHOST" && return 0
    grep -qF "$INCLUDE_ANCHOR" "$VHOST" \
        || fatal "Could not find the Authelia include line in ${VHOST#${HERMES_ROOT}/}; add this line to its 443 server block by hand:
$INCLUDE_LINE"
    local real bak
    real="$(readlink -f "$VHOST")"
    bak="${real}.pre-office-$(date +%Y%m%d%H%M%S)"
    cp -p "$real" "$bak"
    # Insert after the first Authelia include only (the 443 server block).
    awk -v anchor="$INCLUDE_ANCHOR" -v line="$INCLUDE_LINE" '
        { print }
        !done && index($0, anchor) { print line; done = 1 }
    ' "$bak" > "$real"
    # Keep the backup out of sites-available so nginx never loads it.
    mkdir -p "${NGINX_DIR}/.office-backups"
    chmod 700 "${NGINX_DIR}/.office-backups"
    mv "$bak" "${NGINX_DIR}/.office-backups/"
    log "Added the Office include line to ${VHOST#${HERMES_ROOT}/} (original in config/nginx/etc/nginx/.office-backups/)"
}

install_snippet() {
    [[ -f "$SNIPPET_TEMPLATE" ]] || fatal "Missing template ${SNIPPET_TEMPLATE#${HERMES_ROOT}/}"
    local had=0 old=""
    if [[ -f "$SNIPPET" ]]; then
        had=1
        cmp -s "$SNIPPET_TEMPLATE" "$SNIPPET" && return 0
        old="$(mktemp)"
        cp -p "$SNIPPET" "$old"
    fi
    cp "$SNIPPET_TEMPLATE" "$SNIPPET"
    chmod 644 "$SNIPPET"
    if ! nginx_reload; then
        if (( had )); then cp -p "$old" "$SNIPPET"; else rm -f "$SNIPPET"; fi
        [[ -n "$old" ]] && rm -f "$old"
        nginx_reload || true
        fatal "nginx rejected the Office paths; change undone. Run: docker exec hermes_nginx nginx -t"
    fi
    [[ -n "$old" ]] && rm -f "$old"
    log "nginx: Office paths active."
}

remove_snippet() {
    [[ -f "$SNIPPET" ]] || return 0
    rm -f "$SNIPPET"
    nginx_reload || warn "nginx reload failed; run: docker exec hermes_nginx nginx -t"
    log "nginx: Office paths removed."
}

# ---------------------------------------------------------------------------
# Nextcloud richdocuments
# ---------------------------------------------------------------------------
configure_nextcloud() {
    local host="$1" subnet state
    subnet="$(env_get IPV4SUBNET)"
    [[ "$subnet" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || fatal "IPV4SUBNET in .env is not like 172.16.32"

    state="$(app_state)"
    if [[ "$state" == missing ]]; then
        log "Installing the Nextcloud Office app (richdocuments) from the Nextcloud app store..."
        occ app:install richdocuments \
            || fatal "Could not install richdocuments. Nextcloud needs to reach apps.nextcloud.com. Fix that, then re-run: sudo ./scripts/office.sh enable"
    elif [[ "$state" == disabled ]]; then
        occ app:enable richdocuments >/dev/null || fatal "Could not enable richdocuments."
    fi

    # wopi_url: how Nextcloud reaches Collabora (internal network).
    # wopi_allowlist: only the Hermes container network may call Nextcloud's
    # WOPI endpoints (Collabora reaches them through nginx on the console host).
    occ config:app:set richdocuments wopi_url --value="$WOPI_URL" >/dev/null
    occ config:app:set richdocuments wopi_allowlist --value="${subnet}.0/24" >/dev/null
    occ config:app:set richdocuments disable_certificate_verification --value="no" >/dev/null
    # Reads Collabora's discovery and sets public_wopi_url (the browser-facing
    # address, https://<console host>) from it.
    if ! occ richdocuments:activate-config; then
        fatal "richdocuments:activate-config failed. Check: sudo ./scripts/office.sh status"
    fi

    local pub
    pub="$(occ config:app:get richdocuments public_wopi_url 2>/dev/null | tr -d '\r' || true)"
    if [[ "${pub%/}" != "https://${host}" ]]; then
        warn "Nextcloud's public Office address is '${pub}', expected 'https://${host}'."
        warn "Browsers will not reach the editor. Re-run: sudo ./scripts/office.sh reconfigure"
    fi
    log "Nextcloud: Office app enabled, pointed at Collabora."
}

# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------
preflight() {
    [[ $EUID -eq 0 ]] || fatal "Run as root: sudo $0 $*"
    command -v docker >/dev/null || fatal "docker not found"
    [[ -f "$ENV_FILE" ]] || fatal "No .env in $HERMES_ROOT"
}

free_mb() {
    awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo
}

# Collabora's jail needs Landlock when it runs without capabilities.
landlock_ok() {
    [[ -r /sys/kernel/security/lsm ]] || return 0
    grep -q landlock /sys/kernel/security/lsm
}

public_check() {
    local host="$1" code
    code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 \
        --resolve "${host}:443:127.0.0.1" "https://${host}/hosting/discovery" 2>/dev/null || true)"
    echo "${code:-000}"
}

admin_check() {
    local host="$1" code
    code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 \
        --resolve "${host}:443:127.0.0.1" "https://${host}/browser/dist/admin/admin.html" 2>/dev/null || true)"
    echo "${code:-000}"
}

# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------
do_status() {
    local host state ver
    host="$(console_host || echo '?')"
    echo -e "${BOLD}Nextcloud Office (Collabora Online)${NC}"
    if profile_on; then echo "  Turned on in .env:      yes"; else echo "  Turned on in .env:      no"; fi
    if running hermes_collabora; then
        ver="$(docker inspect hermes_collabora --format '{{.Config.Image}}' 2>/dev/null || true)"
        echo "  Collabora container:    running (${ver})"
        if [[ "$ver" == collabora/code:* ]]; then
            echo -e "  Edition:                ${YELLOW}CODE (not intended for production use)${NC}"
        fi
    else
        echo "  Collabora container:    not running"
    fi
    if [[ -f "$SNIPPET" ]]; then echo "  nginx Office paths:     present"; else echo "  nginx Office paths:     absent"; fi
    if running hermes_nextcloud; then
        state="$(app_state)"
        echo "  Nextcloud Office app:   ${state}"
        if [[ "$state" == enabled ]]; then
            echo "  wopi_url:               $(occ config:app:get richdocuments wopi_url 2>/dev/null || echo unset)"
            echo "  public_wopi_url:        $(occ config:app:get richdocuments public_wopi_url 2>/dev/null || echo unset)"
        fi
    else
        echo "  Nextcloud Office app:   unknown (hermes_nextcloud not running)"
    fi
    if [[ -f "$SNIPPET" && "$host" != '?' ]]; then
        echo "  Discovery via nginx:    HTTP $(public_check "$host") (200 expected)"
        echo "  Admin console via nginx: HTTP $(admin_check "$host") (403 expected)"
    fi
}

# Shown on every first enable. Requires typing "accept"; -y does not skip it.
licence_notice() {
    echo -e "${YELLOW}${BOLD}"
    echo "  +----------------------------------------------------------------+"
    echo "  |  LICENCE NOTICE: Collabora Online Development Edition (CODE)   |"
    echo "  +----------------------------------------------------------------+"
    echo "  |  Nextcloud Office runs Collabora's own image, collabora/code.  |"
    echo "  |  CODE is Collabora's free edition and is NOT intended for      |"
    echo "  |  production use.                                               |"
    echo "  |                                                                |"
    echo "  |  The Collabora licence is yours, not Hermes SEG's. Hermes SEG  |"
    echo "  |  does not ship, rebuild or support Collabora.                  |"
    echo "  |                                                                |"
    echo "  |  For production, buy a Collabora subscription:                 |"
    echo "  |  https://www.collaboraoffice.com/                              |"
    echo "  +----------------------------------------------------------------+"
    echo -e "${NC}"
    if (( ACCEPT_LICENCE )); then
        log "Licence notice accepted with --accept-code-licence."
        return 0
    fi
    [[ -t 0 ]] || fatal "No terminal to accept the licence notice. Re-run with --accept-code-licence."
    local ans
    read -r -p "Type accept to continue: " ans
    [[ "$ans" == accept ]] || fatal "Licence notice not accepted; nothing changed."
}

do_enable() {
    local host
    running hermes_nextcloud || fatal "hermes_nextcloud is not running. Start the stack first: docker compose up -d"
    host="$(console_host)" || fatal "Could not determine the console host (Console Settings, or HERMES_HOSTNAME in .env)."

    if ! landlock_ok; then
        warn "This kernel does not have Landlock enabled. Collabora runs without"
        warn "capabilities and relies on Landlock to isolate documents."
        confirm "Continue anyway?" || exit 1
    fi
    local mb
    mb="$(free_mb)"
    if (( mb < MIN_FREE_MB )); then
        warn "Only ${mb} MB of memory is available. Collabora needs about 500 MB idle"
        warn "and 1 to 2 GB under use."
        confirm "Continue anyway?" || exit 1
    fi
    if ! profile_on; then
        licence_notice
        confirm "Turn on Nextcloud Office for https://${host}?" || exit 1
    fi

    backup_env
    profile_add
    env_set OFFICE_HOSTNAME "$host"
    log ".env: COMPOSE_PROFILES=$(env_get COMPOSE_PROFILES), OFFICE_HOSTNAME=${host}"

    log "Starting hermes_collabora (the first start downloads about 1 GB)..."
    compose up -d hermes_collabora
    log "Waiting for Collabora to answer..."
    wait_for_collabora || fatal "Collabora did not answer within 90 seconds. Check: docker logs hermes_collabora"

    ensure_include
    install_snippet
    configure_nextcloud "$host"

    local code
    code="$(public_check "$host")"
    if [[ "$code" == 200 ]]; then
        log "Done. Open a document in Nextcloud Files to check."
    else
        warn "Office discovery through nginx returned HTTP ${code} (expected 200)."
        warn "Check: sudo ./scripts/office.sh status"
    fi
}

do_disable() {
    if ! profile_on && ! running hermes_collabora && [[ ! -f "$SNIPPET" ]]; then
        log "Nextcloud Office is already off."
        return 0
    fi
    confirm "Turn off Nextcloud Office? Documents stay in Nextcloud; only the editor goes away." || exit 1

    if running hermes_nextcloud && [[ "$(app_state)" == enabled ]]; then
        occ app:disable richdocuments >/dev/null && log "Nextcloud: Office app disabled."
    fi
    remove_snippet
    if docker ps -a --format '{{.Names}}' | grep -qx hermes_collabora; then
        docker stop hermes_collabora >/dev/null 2>&1 || true
        docker rm hermes_collabora >/dev/null 2>&1 || true
        log "Removed the hermes_collabora container."
    fi
    if profile_on || grep -qE '^OFFICE_HOSTNAME=' "$ENV_FILE"; then
        backup_env
        profile_remove
        env_unset OFFICE_HOSTNAME
        log ".env: office profile removed."
    fi
    log "Nextcloud Office is off."
}

# Re-apply everything for an install where Office is on. Safe to run any
# time; does nothing when Office is off.
do_reconfigure() {
    if ! profile_on; then
        log "Nextcloud Office is off; nothing to reconfigure."
        return 0
    fi
    running hermes_nextcloud || fatal "hermes_nextcloud is not running."
    local host
    host="$(console_host)" || fatal "Could not determine the console host."
    if [[ "$(env_get OFFICE_HOSTNAME)" != "$host" ]]; then
        backup_env
        env_set OFFICE_HOSTNAME "$host"
        log ".env: OFFICE_HOSTNAME=${host}"
    fi
    # Recreates the container only if its image or settings changed.
    compose up -d hermes_collabora
    wait_for_collabora || fatal "Collabora did not answer within 90 seconds. Check: docker logs hermes_collabora"
    ensure_include
    install_snippet
    configure_nextcloud "$host"
}

menu() {
    do_status
    echo
    echo "  1) Turn Office on"
    echo "  2) Turn Office off"
    echo "  3) Re-apply settings"
    echo "  q) Quit"
    local c
    read -r -p "Choose: " c
    case "$c" in
        1) do_enable ;;
        2) do_disable ;;
        3) do_reconfigure ;;
        *) exit 0 ;;
    esac
}

# ---------------------------------------------------------------------------
ACTION="${1:-}"
[[ $# -gt 0 ]] && shift
for a in "$@"; do
    case "$a" in
        -y|--yes) ASSUME_YES=1 ;;
        --accept-code-licence) ACCEPT_LICENCE=1 ;;
        *) fatal "Unknown option: $a" ;;
    esac
done

case "$ACTION" in
    status)      preflight; do_status ;;
    enable)      preflight; do_enable ;;
    disable)     preflight; do_disable ;;
    reconfigure) preflight; ASSUME_YES=1; do_reconfigure ;;
    "")          preflight; menu ;;
    -h|--help)   sed -n '2,36p' "$0" ;;
    *)           fatal "Unknown action '$ACTION'. Use: status, enable, disable, reconfigure" ;;
esac
