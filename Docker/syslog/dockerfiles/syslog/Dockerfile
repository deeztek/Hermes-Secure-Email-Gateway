FROM ubuntu:24.04

LABEL maintainer="Deeztek <support@deeztek.com>"
LABEL description="Log collector for Hermes SEG: writes service logs to the System Logs database and forwards them to a remote syslog server (#432, #435)"

ENV DEBIAN_FRONTEND=noninteractive

# rsyslog, its MySQL output, and TLS for remote forwarding (#435). perl-base
# (masking filter) and logger (Send test message) are already in the base
# image. The configuration is NOT copied in: it is bind-mounted from
# config/syslog/ so it can be changed without a rebuild.
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        rsyslog \
        rsyslog-mysql \
        rsyslog-gnutls \
        tzdata \
    && rm -rf /var/lib/apt/lists/* /etc/rsyslog.d/*

COPY dockerfiles/syslog/entrypoint.sh /usr/local/bin/entrypoint.sh
COPY dockerfiles/syslog/hermes-log-mask /usr/local/bin/hermes-log-mask
RUN chmod 755 /usr/local/bin/entrypoint.sh /usr/local/bin/hermes-log-mask

# Docker containers send their output here (logging driver "syslog")
EXPOSE 514/udp

HEALTHCHECK --interval=60s --timeout=5s --start-period=20s --retries=3 \
    CMD kill -0 "$(cat /run/rsyslogd.pid)" || exit 1

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
