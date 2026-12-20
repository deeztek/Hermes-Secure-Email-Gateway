#!/bin/bash

echo "Starting Hermes SEG Mail Filter"

echo "Settings Permission on Amavis Directories"
chown -R amavis:amavis /var/lib/amavis
chown -R amavis:amavis /mnt/data/amavis

echo "Settings Persmissions on SpamAssassin Directories"
# The Bayes database lives in /opt/hermes/sa-bayes (bayes_path in local.cf);
# /sa-bayes is an older, unused mount. amavis owns it because amavis scans
# and learns. Debian's daily spamassassin-maint (enabled below, CRON=1) runs
# as debian-spamd and merges the Bayes journal, which renames and removes
# files and so needs write on the DIRECTORY: give the amavis group write,
# setgid so new files keep the group, and put debian-spamd in that group
# (#357; before this it logged "cannot write to .../bayes_journal").
mkdir -p /opt/hermes/sa-bayes
chown -R amavis:amavis /opt/hermes/sa-bayes
chmod 2775 /opt/hermes/sa-bayes
if id debian-spamd >/dev/null 2>&1; then
    usermod -a -G amavis debian-spamd
fi

echo "Setting Permissions on ClamAV Directory"
chown -R clamav /var/lib/clamav

echo "Setting Permissions on Fangfrisch files"

chmod +x /usr/local/bin/setup-clamav-sigs && \
chown root:clamav /etc/fangfrisch/fangfrisch.conf && \
chmod 640 /etc/fangfrisch/fangfrisch.conf && \
chown -R clamav /var/lib/fangfrisch/

echo "Checking to see if Fangfrisch Database Exists"
if [ ! -f "/var/lib/fangfrisch/db.sqlite" ]; then
      echo "Fangfisch Database does not exist, creating..."
      /bin/su -c "/usr/bin/fangfrisch --conf /etc/fangfrisch/fangfrisch.conf initdb" -s /bin/bash clamav
   fi

# SpamAssassin rule updates are done by /usr/local/bin/hermes-sa-update (#412),
# run below and by the Ofelia job hermes-sa-update. Debian's
# /etc/cron.daily/spamassassin is left at CRON=0: in this container it sees
# /run/systemd/, tries to convert itself to a systemd timer and never updates.

echo "Starting Syslog"
# A docker restart keeps the old PID file; if its PID now belongs to another
# process here, rsyslogd would refuse to start and the log would be lost.
rm -f /run/rsyslogd.pid
/usr/sbin/rsyslogd

echo "Starting Cron"
service cron start

echo "Starting ClamAV"
service clamav-daemon start

echo "Staring ClamAV Freshclam"
service clamav-freshclam start

# amavisd refuses to load any /etc/amavis/conf.d/* file not owned by
# root:root (see Amavis::Conf hardening). Volume-mounted files from the
# host can land with non-root ownership; normalize before start so a
# fresh upload doesn't break the container.
echo "Normalizing ownership on Amavis config files"
chown root:root /etc/amavis/conf.d/* 2>/dev/null || true

echo "Starting Amavis"
service amavis start

# /var/lib/spamassassin is not a volume, so a new container starts on the
# rules shipped with the package. Bring them current in the background once
# amavis is up; retried in case the network or DNS is not ready yet.
echo "Scheduling SpamAssassin rule update"
(
    for attempt in 1 2 3; do
        sleep 60
        /usr/local/bin/hermes-sa-update && break
    done
) &

echo "Startup Complete"


#Output to Docker logs and Keep Container Alive
#exec tail -f /dev/null
exec tail -f /var/log/syslog

