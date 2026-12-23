#!/usr/bin/env bash
# #333: body milter log lines carry the message's queue ID and Message-ID;
# the Detailed message processing logging switch (a file holding the time it
# turns itself off) adds "not applied" reasons and a per-message summary, and
# only while it has not expired. Loads the repo's hermes-body-milter in a
# THROWAWAY container of the hermes_body_milter image with no network;
# nothing live is touched.
source "$(dirname "$0")/../lib.sh"

image="${BODY_MILTER_TEST_IMAGE:-$(docker inspect -f '{{.Config.Image}}' hermes_body_milter 2>/dev/null)}"
[[ -n "$image" ]] || skip "hermes_body_milter is not running (needed for its image)"
milter="${BODY_MILTER_TEST_SRC:-$HERMES_ROOT/Docker/body_milter/config/usr/local/bin/hermes-body-milter}"
[[ -f "$milter" ]] || { fail "milter not found: $milter"; done_check; }

out="$(docker run --rm --network none --entrypoint python3 \
        -v "$milter:/t/milter.py:ro" "$image" -I -c '
import importlib.machinery, importlib.util, io, logging, tempfile, time
ld = tempfile.NamedTemporaryFile("w", delete=False)
ld.write("example.com OK\n"); ld.close()
loader = importlib.machinery.SourceFileLoader("hbm", "/t/milter.py")
spec = importlib.util.spec_from_loader("hbm", loader)
m = importlib.util.module_from_spec(spec); loader.exec_module(m)
m.local_domains = m.LocalDomains(ld.name)

failed = []
def check(label, ok):
    print(("PASS" if ok else "FAIL") + "\t" + label)
    if not ok:
        failed.append(label)

# --- the switch file -------------------------------------------------------
flag = tempfile.NamedTemporaryFile("w", delete=False); flag.close()
def set_flag(text):
    # Rewritten in quick succession on purpose: the milter must see each
    # value even when the file keeps the same modification time.
    with open(flag.name, "w") as f: f.write(text)
m.detailed_logging = m.DetailedLogging(flag.name + ".missing")
check("no switch file: detailed logging is off", not m.detailed_logging.active())
m.detailed_logging = m.DetailedLogging(flag.name)
set_flag(str(int(time.time()) + 3600))
check("end time in the future: detailed logging is on", m.detailed_logging.active())
set_flag(str(int(time.time()) - 5))
check("end time passed: detailed logging is off again", not m.detailed_logging.active())
set_flag("garbage")
check("unreadable value: detailed logging is off", not m.detailed_logging.active())
set_flag(str(int(time.time()) + 365 * 86400))
check("an end time a year away is capped at 7 days",
      m.detailed_logging.until() <= int(time.time()) + 7 * 86400 + 1)

# --- log capture with the production format --------------------------------
buf = io.StringIO()
h = logging.StreamHandler(buf)
h.setFormatter(logging.Formatter("%(levelname)s %(name)s: %(message)s%(msgref)s"))
h.addFilter(m.MessageRefFilter())
logging.getLogger().addHandler(h)
logging.getLogger().setLevel(logging.INFO)

class FakeMilter(m.HermesBodyMilter):
    def __init__(self, macros):
        super().__init__(); self._macros = macros; self._protocol = 0
    def getsymval(self, name):
        return self._macros.get(name)

def run(msgid, sender="a@example.com", rcpt="x@gmail.com"):
    buf.seek(0); buf.truncate()
    f = FakeMilter({"{daemon_name}": "ORIGINATING", "i": "4ABC12DEF3"})
    f.connect("h", 0, ("203.0.113.9", 1)); f.envfrom("<%s>" % sender); f.envrcpt("<%s>" % rcpt)
    f.header("From", sender); f.header("Message-ID", msgid); f.header("Subject", "t")
    f.body(b"hello\r\n"); f.eom()
    return buf.getvalue()

set_flag(str(int(time.time()) + 3600))
txt = run("<t1@example.com>")
first_txt = txt
lines = [l for l in txt.splitlines() if l.strip()]
check("detailed on: disclaimer reports why it was not applied",
      "disclaimer not applied: no disclaimer set for this sender" in txt)
check("detailed on: signature reports why it was not applied",
      "signature not applied: no signature set for this sender" in txt)
check("detailed on: the external banner reports the direction",
      "external_banner not applied: outbound mail; external_banner runs on inbound mail" in txt)
check("detailed on: a per-message summary is logged",
      "message: direction=outbound trusted=True recipients=1 applied=none" in txt)
check("every line logged for the message carries qid and msgid",
      bool(lines) and all(l.endswith("[qid=4ABC12DEF3 msgid=<t1@example.com>]")
                          for l in lines if "detailed message processing logging" not in l))
check("Link Guard reasons name no links", "http" not in txt)

buf.seek(0); buf.truncate()
m.log.info("after the message")
check("the tag is cleared when the message is done",
      buf.getvalue().strip() == "INFO hermes_body_milter: after the message")

txt = run("<a b\n\tc@example.com>")
check("whitespace and line breaks are removed from the Message-ID tag",
      "msgid=<abc@example.com>]" in txt and "\n\tc@" not in txt)

set_flag(str(int(time.time()) - 5))
txt = run("<t2@example.com>")
check("detailed off: no not-applied or summary lines",
      "not applied" not in txt and "message: direction" not in txt)
check("switching off is logged once", "detailed message processing logging off" in txt)

# On failure, show what the milter logged so the cause is visible.
if failed:
    import platform, sys
    try:
        import Milter; mv = getattr(Milter, "__version__", "?")
    except Exception:
        mv = "?"
    print("DETAIL\tpython %s, pymilter %s, logger level %s, switch until %s, now %d" % (
        platform.python_version(), mv, m.log.level, m.detailed_logging.until(), int(time.time())))
    for l in first_txt.splitlines():
        if l.strip():
            print("DETAIL\t" + l)
' 2>&1)"

[[ -n "$out" ]] || { fail "test produced no output"; done_check; }
while IFS=$'\t' read -r verdict label; do
    case "$verdict" in
        PASS) pass "$label (#333)" ;;
        DETAIL) echo "        $label" ;;
        FAIL) fail "$label (#333)" ;;
        *)    fail "unexpected output: $verdict $label" ;;
    esac
done <<< "$out"
done_check
