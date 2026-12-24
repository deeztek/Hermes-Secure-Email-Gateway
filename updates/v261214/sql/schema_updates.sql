-- =====================================================================
-- Hermes SEG v261214 schema updates
-- =====================================================================

-- ---------------------------------------------------------------------
-- Outbound TLS was switched off on installs without a relay host, whatever
-- SMTP TLS Settings showed. Set it to opportunistic there. It is not copied
-- from SMTP TLS Mode: an upgrade must not start refusing to deliver to servers
-- without TLS. Saving SMTP TLS Settings applies the mode shown there to both
-- directions. Left alone: installs with a relay host, and installs where
-- outbound TLS is already on. Installs from a legacy server can hold the
-- setting twice; only the newest row is enabled.
-- FRESH-INSTALL: n/a  hermes_install.sql seeds the rows enabled with may
-- ---------------------------------------------------------------------
INSERT INTO parameters (parameter, module, editable, conf_file, child, enabled, applied, action)
SELECT 'smtp_tls_security_level', 'postfix', 1, 'main.cf', 2, 0, 1, 'NONE' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM parameters WHERE parameter = 'smtp_tls_security_level' AND child = 2);

INSERT INTO parameters (parameter, module, editable, conf_file, parent_name, child, enabled, applied, action)
SELECT 'may', 'postfix', 1, 'main.cf', 'smtp_tls_security_level', 1, 0, 1, 'NONE' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM parameters WHERE parent_name = 'smtp_tls_security_level' AND child = 1);

SET @out_parent = (SELECT MAX(id) FROM parameters WHERE parameter = 'smtp_tls_security_level' AND child = 2);
SET @out_child  = (SELECT MAX(id) FROM parameters WHERE parent_name = 'smtp_tls_security_level' AND child = 1);
SET @out_on = (SELECT COUNT(*) FROM parameters c
               WHERE c.parent_name = 'smtp_tls_security_level' AND c.child = 1 AND c.enabled = 1 AND c.parameter IN ('may', 'encrypt')
                 AND EXISTS (SELECT 1 FROM parameters p WHERE p.parameter = 'smtp_tls_security_level' AND p.child = 2 AND p.enabled = 1));
SET @relay_on = (SELECT COUNT(*) FROM parameters WHERE parameter = 'relayhost' AND child = 2 AND enabled = 1);
SET @turn_on = IF(@out_on = 0 AND @relay_on = 0, 1, 0);

UPDATE parameters SET enabled = 0
WHERE @turn_on = 1
  AND ((parameter = 'smtp_tls_security_level' AND child = 2) OR (parent_name = 'smtp_tls_security_level' AND child = 1));
UPDATE parameters SET enabled = 1 WHERE @turn_on = 1 AND id = @out_parent;
UPDATE parameters SET enabled = 1, parameter = 'may' WHERE @turn_on = 1 AND id = @out_child;

-- ---------------------------------------------------------------------
-- Remote syslog forwarding (System Logs, Pro, #435). Off until set up.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  same rows
-- ---------------------------------------------------------------------
INSERT IGNORE INTO `system_settings` (`parameter`, `value`) VALUES
  ('syslog_forward_enabled', '0'),
  ('syslog_forward_host', ''),
  ('syslog_forward_port', '514'),
  ('syslog_forward_protocol', 'tcp'),
  ('syslog_forward_format', 'rfc5424'),
  ('syslog_forward_tls_check', 'name');

-- ---------------------------------------------------------------------
-- Mail archive cleanup. The old one measured the Docker disk instead of the
-- archive disk, so it never ran. The new one runs hourly with these settings.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  same rows and table
-- ---------------------------------------------------------------------
INSERT IGNORE INTO `system_settings` (`parameter`, `value`) VALUES
  ('archive_cleanup_start', '90'),
  ('archive_cleanup_target', '85'),
  ('archive_cleanup_min_days', '30');

CREATE TABLE IF NOT EXISTS `archive_cleanup_log` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `run_at` datetime NOT NULL,
  `status` varchar(10) NOT NULL,
  `usage_before` int(11) NOT NULL DEFAULT 0,
  `usage_after` int(11) NOT NULL DEFAULT 0,
  `messages` bigint(20) NOT NULL DEFAULT 0,
  `files` bigint(20) NOT NULL DEFAULT 0,
  `bytes` bigint(20) NOT NULL DEFAULT 0,
  `oldest_kept` datetime DEFAULT NULL,
  `notified` tinyint(3) NOT NULL DEFAULT 0,
  `detail` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_archive_cleanup_run_at` (`run_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;

INSERT INTO `ofelia_jobs`
  (`job_name`, `description`, `schedule`, `command`, `container`, `image`, `user`, `volume`, `network`, `type`, `active`, `no_overlap`)
SELECT '[job-exec "hermes-archive-cleanup"]',
       'Deletes the oldest archived mail when the archive disk reaches the level set under System Settings, Mail Archive Cleanup. Leave enabled: every message is archived, so without it the disk fills, and a full disk defers all mail.',
       '0 15 * * * *',
       '/usr/bin/curl --silent http://localhost:8888/schedule/archive_cleanup.cfm',
       'hermes_commandbox', NULL, NULL, NULL, NULL, 'hermes', 1, 1
WHERE NOT EXISTS (
  SELECT 1 FROM `ofelia_jobs` WHERE `job_name` = '[job-exec "hermes-archive-cleanup"]'
);

UPDATE `ofelia_jobs` SET `description` =
  'Deletes System Logs entries older than the Log Retention setting. Leave enabled: without it the log database grows until the disk is full, and a full disk defers all mail.'
  WHERE `job_name` LIKE '%hermes-message-cleanup%';

-- ---------------------------------------------------------------------
-- Disk Space Health Check. Nothing warned about full disks: the old check
-- measured the wrong disk. Settings on System Notifications.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  same rows and table
-- ---------------------------------------------------------------------
-- Health Checks (System Notifications): disk percent, mail queue messages
INSERT IGNORE INTO `system_settings` (`parameter`, `value`) VALUES
  ('disk_alert_threshold', '85'),
  ('mailqueue_alert_threshold', '20');

CREATE TABLE IF NOT EXISTS `disk_space_alerts` (
  `disk` varchar(255) NOT NULL,
  `areas` varchar(255) NOT NULL DEFAULT '',
  `last_alert` datetime NOT NULL,
  `last_usage` int(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`disk`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;

-- Pushover switch for the Disk Space Health Check. Like the mail queue check
-- below, the check always runs and always e-mails, so ofelia_job_name is ''.
INSERT IGNORE INTO `pushover_notifications` (`name`,`display_name`,`description`,`ofelia_job_name`,`enabled`,`category`)
VALUES ('disk_space_check','Disk Space Health Check','Sends a Pushover alert when a disk reaches the warning level set under System Notifications, Health Checks. The e-mail warning is sent either way.','',1,'health');

-- Disk Space Health Check: every 15 minutes, all five storage areas.
INSERT INTO `ofelia_jobs`
  (`job_name`, `description`, `schedule`, `command`, `container`, `image`, `user`, `volume`, `network`, `type`, `active`, `no_overlap`)
SELECT '[job-exec "hermes-health-check-disk"]',
       'Warns the administrator by e-mail, and by Pushover when it is set up, when a disk reaches the threshold set under System Notifications, Disk Space Health Check. Leave enabled: a full disk defers all mail.',
       '@every 15m',
       '/usr/bin/curl --silent http://localhost:8888/schedule/health_check_disk.cfm',
       'hermes_commandbox', NULL, NULL, NULL, NULL, 'hermes', 1, 1
WHERE NOT EXISTS (
  SELECT 1 FROM `ofelia_jobs` WHERE `job_name` = '[job-exec "hermes-health-check-disk"]'
);

-- ---------------------------------------------------------------------
-- Mail Queue Health Check works like the Disk Space Health Check: it always
-- runs and always e-mails; its System Notifications switch controls only the
-- Pushover copy. Before, the switch and the Pushover setting turned the whole
-- check on and off, so installs without Pushover had no mail queue warning.
-- Re-enables the job; UPGRADE-NOTES.txt says so.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  same rows
-- ---------------------------------------------------------------------
UPDATE `ofelia_jobs` SET `type` = 'hermes', `active` = '1',
  `description` = 'Watches the outbound mail queue and warns the administrator by e-mail, and by Pushover when it is set up, when it grows past its threshold, which is the earliest sign that delivery has stalled.'
  WHERE `job_name` LIKE '%hermes-health-check-mailqueue%';

UPDATE `pushover_notifications` SET `ofelia_job_name` = '',
  `description` = 'Sends a Pushover alert when the mail queue holds more messages than the warning level set under System Notifications, Health Checks. The e-mail warning is sent either way.'
  WHERE `name` = 'mailqueue_check';

-- ---------------------------------------------------------------------
-- Intrusion Prevention jail for repeated invalid Link Guard links (#433).
-- Before, only Link Guard's per-minute rate limit applied. Marked not
-- synced; post_upgrade.cfm regenerates jail.local, which clears the flag.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql
-- ---------------------------------------------------------------------
INSERT INTO intrusion_prevention_jails
  (jail_name, display_name, description, filter_name, action_name, logpath, port, maxretry, findtime, bantime, enabled, config_synced)
SELECT 'linkguard', 'Link Guard (Invalid Links)', 'Blocks addresses that keep requesting invalid or expired Link Guard links. Web ports only, so mail delivery is not affected.', 'hermes-linkguard', 'hermes-iptables-linkguard', '/remotelogs/nginx/nginx/hermes_access.log', 'http,https', 30, 600, 1800, 1, 0
 WHERE NOT EXISTS (SELECT 1 FROM intrusion_prevention_jails WHERE jail_name = 'linkguard');

-- ---------------------------------------------------------------------
-- The authelia jail's port list (http,https,9091) was never used: its
-- action bans the address on every port, like the other login jails, and
-- 9091 is not published. Cleared so jail.local no longer suggests a
-- web-only ban. Only touches the seeded value; post_upgrade.cfm
-- regenerates jail.local for the new linkguard jail in the same upgrade.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql
-- ---------------------------------------------------------------------
UPDATE intrusion_prevention_jails SET port = NULL, config_synced = 0
 WHERE jail_name = 'authelia' AND port = 'http,https,9091';

-- ---------------------------------------------------------------------
-- Intrusion Prevention ban history (#431). fail2ban_ips holds current
-- bans only, so the dashboard chart needs its own log. History starts
-- at the upgrade; earlier bans cannot be recovered.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  same table
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `fail2ban_ban_log` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `ip` varchar(255) NOT NULL,
  `jail` varchar(100) NOT NULL DEFAULT '',
  `ban_source` varchar(255) DEFAULT '',
  `ban_type` varchar(255) DEFAULT '',
  `banned_at` datetime NOT NULL,
  `unbanned_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_ban_log_banned_at` (`banned_at`),
  KEY `idx_ban_log_ip_jail` (`ip`(64), `jail`, `unbanned_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;

-- ---------------------------------------------------------------------
-- Aliases left behind by a deleted domain (#320). Until v261012 a mailbox
-- domain could be deleted while it still had aliases; the rows stayed live
-- in Postfix's alias lookup, and re-adding the domain brought them back.
-- Deletion has been refused while aliases exist since v261012; this
-- removes the rows stranded before that. Matched on the address's domain,
-- since domain_id points at a domains row that is gone. A catch-all
-- ("@domain") is matched the same way. Idempotent: a second run matches
-- nothing.
-- FRESH-INSTALL: n/a  repairs data only a pre-existing install can have
-- ---------------------------------------------------------------------
DELETE a FROM mailbox_aliases a
 WHERE NOT EXISTS (
       SELECT 1 FROM domains d
        WHERE d.domain = SUBSTRING_INDEX(a.alias_address, '@', -1)
       );

-- ---------------------------------------------------------------------
-- Index for the dashboard's inbound / outbound split (#437)
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  msgs DDL carries idx_msgs_time_orig_content
--
-- Messages Processed now also counts per direction (msgs.originating).
-- (time_num, originating, content) answers that GROUP BY from the index
-- alone, as idx_msgs_time_content does for the per-type counts. Built
-- online; on a large archive it can take a few minutes.
-- ---------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_msgs_time_orig_content ON msgs (time_num, originating, content) ALGORITHM=INPLACE LOCK=NONE;

-- ---------------------------------------------------------------------
-- Link Guard VirusTotal settings
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  parameters2 linkguard seed rows
--
-- VirusTotal engines needed to block a link (1-10) and whether
-- fewer hits warn instead of passing as clean. Pushed to the engine on the
-- next Link Guard save or reload.
INSERT INTO `parameters2` (`parameter`,`value2`,`module`,`active`,`applied`) SELECT 'vt_block_engines','2','linkguard',1,1 WHERE NOT EXISTS (SELECT 1 FROM `parameters2` WHERE `module`='linkguard' AND `parameter`='vt_block_engines');
INSERT INTO `parameters2` (`parameter`,`value2`,`module`,`active`,`applied`) SELECT 'vt_below_threshold_warn','1','linkguard',1,1 WHERE NOT EXISTS (SELECT 1 FROM `parameters2` WHERE `module`='linkguard' AND `parameter`='vt_below_threshold_warn');

-- ---------------------------------------------------------------------
-- Version stamp -- MUST be the last statement (advances build_no so
-- the update orchestrator records this release as applied).
-- FRESH-INSTALL: n/a  the installer sets build_no directly for a fresh install
-- ---------------------------------------------------------------------
UPDATE system_settings SET value = 'v261214' WHERE parameter = 'build_no';
