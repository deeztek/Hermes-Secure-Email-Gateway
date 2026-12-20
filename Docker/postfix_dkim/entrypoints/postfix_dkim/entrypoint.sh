#!/bin/bash

echo "Starting Hermes SEG Postfix OpenDKIM"

echo "Setting Permissions"
chown syslog:adm /var/log
chmod 0775 /var/log

echo "Configuring OpenDKIM"
usermod -a -G opendkim postfix

echo "Setting DKIM key permissions"
if [ -d "/opt/hermes/dkim" ]; then
    chown -R opendkim:opendkim /opt/hermes/dkim/
    chmod 600 /opt/hermes/dkim/keys/*.private 2>/dev/null || true
fi

echo "Starting Rsyslog"
# A docker restart keeps the old PID file; if its PID now belongs to another
# process here, rsyslogd would refuse to start and the log would be lost.
rm -f /run/rsyslogd.pid
/usr/sbin/rsyslogd

# Populate Postfix chroot with DNS/name resolution files (required without systemd)
echo "Setting up Postfix chroot..."
cp /etc/resolv.conf /var/spool/postfix/etc/resolv.conf
cp /etc/nsswitch.conf /var/spool/postfix/etc/nsswitch.conf
cp /etc/services /var/spool/postfix/etc/services
cp /etc/hosts /var/spool/postfix/etc/hosts

# #425: route every MySQL table through proxymap so Postfix processes share a
# few database connections instead of each smtpd/cleanup opening its own (a
# burst of mail ran MariaDB out of connections and deferred mail with 451).
# main.cf is per-host and only regenerated on an admin save, so convert it at
# every start; this is what applies the change on upgrade. Postfix's default
# proxy_read_maps already allows every table setting Hermes uses. Comment
# lines are skipped; proxy:mysql: values do not match, so re-running is a no-op.
if [ -f /etc/postfix/main.cf ]; then
    sed -i -E '/^[[:space:]]*#/!s@(^|[ ,=])mysql:/etc/postfix/@\1proxy:mysql:/etc/postfix/@g' /etc/postfix/main.cf
fi

# #425: drop a stale OpenDMARC milter at 127.0.0.1:54321 (nothing listens
# there; OpenDMARC runs in hermes_dmarc). Some older installs carry it next
# to the working inet:hermes_dmarc:54321; every connection logged a refused
# milter. The database row is removed by the v261130 schema update.
for p in smtpd_milters non_smtpd_milters; do
    v="$(postconf -h "$p" 2>/dev/null)"
    case "$v" in
        *127.0.0.1:54321*)
            v="$(printf '%s' "$v" | sed -E 's/(^|,[[:space:]]*)inet:127\.0\.0\.1:54321[[:space:]]*(,[[:space:]]*)?/\1/; s/,[[:space:]]*$//; s/^[[:space:]]*,[[:space:]]*//')"
            postconf -e "$p = $v"
            ;;
    esac
done

echo "Starting Postfix"
service postfix start

echo "Starting OpenDKIM"
service opendkim start

# #232 multi-instance OpenDKIM: sign-only secondary instance bound to
# :8892 for the post-CipherMail re-injection at master.cf :10026. The
# primary instance above (sv mode, :8891) keeps verifying inbound at
# :25 and signing submission at :587/:465.
echo "Starting OpenDKIM (sign-only secondary instance for :10026)"
/usr/sbin/opendkim -x /etc/opendkim-sign.conf


echo "Startup Complete"


#Output to Docker logs and Keep Container Alive
#exec tail -f /dev/null
exec tail -f /var/log/mail.log

