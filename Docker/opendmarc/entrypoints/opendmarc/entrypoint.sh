#!/bin/bash

echo "Starting Hermes SEG DMARC"

echo "Setting Permissions"
touch /etc/opendmarc/opendmarc.dat
chown -R opendmarc:opendmarc /etc/opendmarc

echo "Starting Ryslog"
# A docker restart keeps the old PID file; if its PID now belongs to another
# process here, rsyslogd would refuse to start and the log would be lost.
rm -f /run/rsyslogd.pid
/usr/sbin/rsyslogd

echo "Creating Syslog and setting permissions"
touch /var/log/syslog
chown syslog:adm /var/log/syslog

echo "Starting OpenDMARC"
/usr/sbin/opendmarc -c /etc/opendmarc/opendmarc.conf


echo "Startup Complete"


#Output to Docker logs and Keep Container Alive
#exec tail -f /dev/null
exec tail -f /var/log/syslog

