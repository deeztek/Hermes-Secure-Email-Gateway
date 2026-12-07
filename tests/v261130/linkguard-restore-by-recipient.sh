#!/usr/bin/env bash
# Link Guard restore is decided by RECIPIENT, not sender: outside recipients
# never get /lg/ links, local recipients keep them. A trusted message to both
# is split: the outside copy (links restored) is re-injected on :10028 and
# those recipients are removed from the original; if re-injection fails the
# restored copy goes to everyone. Loads the repo's hermes-body-milter (or,
# where the host has no Docker/ folder, as on DEV, the one built into the
# image) in a THROWAWAY container of the hermes_body_milter image with no
# network; nothing live is touched.
source "$(dirname "$0")/../lib.sh"

image="${BODY_MILTER_TEST_IMAGE:-$(docker inspect -f '{{.Config.Image}}' hermes_body_milter 2>/dev/null)}"
[[ -n "$image" ]] || skip "hermes_body_milter is not running (needed for its image)"
milter="${BODY_MILTER_TEST_SRC:-$HERMES_ROOT/Docker/body_milter/config/usr/local/bin/hermes-body-milter}"
mount=()
if [[ -f "$milter" ]]; then
    mount=(-v "$milter:/t/milter.py:ro"); src=/t/milter.py
else
    src=/usr/local/bin/hermes-body-milter
    echo "  INFO  no $milter here; testing the milter built into $image"
fi

grep -q '^10028 inet' config/postfix-dkim/etc/postfix/master.cf \
    && pass "master.cf has the :10028 split listener" \
    || fail "master.cf has no :10028 split listener"

out="$(docker run --rm --network none --entrypoint python3 \
        "${mount[@]}" "$image" -I -c '
import importlib.machinery, importlib.util, tempfile
ld = tempfile.NamedTemporaryFile("w", delete=False)
ld.write("example.com OK\n"); ld.close()
loader = importlib.machinery.SourceFileLoader("hbm", "'"$src"'")
spec = importlib.util.spec_from_loader("hbm", loader)
m = importlib.util.module_from_spec(spec); loader.exec_module(m)
m.local_domains = m.LocalDomains(ld.name)
m.log.disabled = True
if not hasattr(m, "plan_delivery"):
    print("FAIL\tmilter has no recipient-based restore"); raise SystemExit

class Fixed:
    def __init__(self, v): self.v = v
    def value(self): return self.v
r = next(x for x in m.MODIFIERS if x.name == "linkguard_restore")
r.key, r.key_prev = Fixed("testkey"), Fixed("")

ORIG = "https://orig.test/page"
TOK = m._lg_mint("testkey", "example.com", ORIG, 30)
BODY = ("see https://hermes.test/lg/?t=" + TOK + " ok\r\n").encode()
HDR = b"Subject: hi\r\nContent-Type: text/plain; charset=utf-8\r\n"
RED = b"X-Sieve-Redirected-From: b@example.com\r\n" + HDR

def text(ctx):
    return ctx.email_message().get_content()

def check(label, ok):
    print(("PASS" if ok else "FAIL") + "\t" + label)

def restored(ctx): return ORIG in text(ctx) and "/lg/" not in text(ctx)
def wrapped(ctx): return "/lg/" in text(ctx)

p = m.plan_delivery("x@gmail.com", ["<y@outlook.com>"], HDR, BODY, True)
check("outside sender forwarded to outside by a trusted server: restored", restored(p.ctx) and not p.outside)
p = m.plan_delivery("b@example.com", ["<y@outlook.com>"], RED, BODY, True)
check("Sieve redirect to an outside address: restored", restored(p.ctx) and not p.outside)
p = m.plan_delivery("a@example.com", ["<b@example.com>"], HDR, BODY, True)
check("colleague mail, all local: links stay wrapped", wrapped(p.ctx) and not p.outside)
p = m.plan_delivery("x@gmail.com", ["<b@example.com>"], HDR, BODY, False)
check("inbound from the internet: links not restored", wrapped(p.ctx) and not p.outside)
p = m.plan_delivery("a@example.com", ["<b@example.com>", "<y@outlook.com>"], HDR, BODY, True)
check("local + outside recipients: split", p.outside == ["<y@outlook.com>"])
check("split: outside copy restored", p.ctx_out is not None and restored(p.ctx_out))
check("split: local copy keeps wrapped links", wrapped(p.ctx))
PLAINBODY = b"no links here\r\n"
p = m.plan_delivery("a@example.com", ["<b@example.com>", "<y@outlook.com>"], HDR, PLAINBODY, True)
check("local + outside, nothing to restore: no split", not p.outside)

class FakeMilter(m.HermesBodyMilter):
    def __init__(self):
        super().__init__(); self.calls = []; self._protocol = 0
    def getsymval(self, name):
        return {"{daemon_name}": "ORIGINATING"}.get(name)
    def replacebody(self, b): self.calls.append(("body", b))
    def chgheader(self, *a): self.calls.append(("chg",) + a)
    def addheader(self, *a): self.calls.append(("add",) + a)
    def delrcpt(self, r): self.calls.append(("del", r))

def run(ok):
    sent = []
    m.reinject = lambda s, rc, d: (sent.append((s, rc, d)), ok)[1]
    f = FakeMilter()
    f.connect("h", 0, ("203.0.113.9", 1)); f.envfrom("<a@example.com>")
    f.envrcpt("<b@example.com>"); f.envrcpt("<y@outlook.com>")
    f.header("Subject", "hi"); f.header("Content-Type", "text/plain; charset=utf-8")
    f.body(BODY); f.eom()
    return f.calls, sent

POL = m.email_policy.default
def body_of(calls):
    b = [c[1] for c in calls if c[0] == "body"]
    if not b:
        return BODY.decode()
    cte = [c[-1] for c in calls if c[0] in ("chg", "add") and c[1] == "Content-Transfer-Encoding" and c[-1]]
    hdr = b"Content-Type: text/plain; charset=utf-8\r\n"
    if cte:
        hdr += b"Content-Transfer-Encoding: " + cte[-1].encode() + b"\r\n"
    return m.message_from_bytes(hdr + b"\r\n" + b[0], policy=POL).get_content()
def sent_text(d):
    return m.message_from_bytes(d, policy=POL).get_content()

calls, sent = run(True)
check("eom split: re-injected only to the outside recipient", len(sent) == 1 and sent[0][1] == ["y@outlook.com"])
check("eom split: re-injected copy has the original link", bool(sent) and ORIG in sent_text(sent[0][2]) and "/lg/" not in sent_text(sent[0][2]))
check("eom split: outside recipient removed from the original", ("del", "<y@outlook.com>") in calls)
check("eom split: local copy keeps wrapped links", "/lg/" in body_of(calls))
calls, sent = run(False)
check("eom re-injection failed: nobody removed", not any(c[0] == "del" for c in calls))
check("eom re-injection failed: restored copy goes to everyone", ORIG in body_of(calls) and "/lg/" not in body_of(calls))
' 2>&1)"

[[ -n "$out" ]] || { fail "test produced no output"; done_check; }
while IFS=$'\t' read -r verdict label; do
    case "$verdict" in
        PASS) pass "$label" ;;
        FAIL) fail "$label" ;;
        *)    [[ -n "$verdict" ]] && fail "unexpected output: $verdict $label" ;;
    esac
done <<< "$out"
done_check
