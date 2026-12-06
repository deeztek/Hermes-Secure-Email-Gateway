-- =====================================================================
-- Hermes SEG v261130 schema updates
-- =====================================================================

-- ---------------------------------------------------------------------
-- System mailbox rule "Move spam to Spam folder" (#424). The baseline put
-- its condition and action in sieve_rules columns that nothing reads, so
-- the rule never reached before.sieve. Add them to the child tables, only
-- where the rule has none. The upgrade then rebuilds before.sieve via
-- schedule/regen_sieve_global.cfm.
-- FRESH-INSTALL: n/a  hermes_install.sql seeds the child rows
-- ---------------------------------------------------------------------
INSERT INTO `sieve_rule_conditions` (`rule_id`,`condition_field`,`condition_type`,`condition_value`,`condition_order`)
SELECT r.`id`,'header','is','X-Spam-Flag: YES',0 FROM `sieve_rules` r
WHERE r.`is_system`=1 AND r.`scope`='global' AND r.`rule_name`='Move spam to Spam folder'
  AND NOT EXISTS (SELECT 1 FROM `sieve_rule_conditions` c WHERE c.`rule_id`=r.`id`);

INSERT INTO `sieve_rule_actions` (`rule_id`,`action_type`,`action_value`,`action_order`)
SELECT r.`id`,'fileinto','Spam',0 FROM `sieve_rules` r
WHERE r.`is_system`=1 AND r.`scope`='global' AND r.`rule_name`='Move spam to Spam folder'
  AND NOT EXISTS (SELECT 1 FROM `sieve_rule_actions` a WHERE a.`rule_id`=r.`id`);

-- Test hosts that ran a pre-release build of v261130 got the condition
-- X-Spam-Status matches "Yes,*", which is hard to read in the admin console.
-- X-Spam-Flag is YES says the same thing: Amavis adds X-Spam-Flag to every
-- message, YES exactly when it tags it as spam. Change it only while the
-- rule still has the old condition, so an admin's own edit is never touched.
-- FRESH-INSTALL: n/a  hermes_install.sql seeds the X-Spam-Flag condition
UPDATE `sieve_rule_conditions` c
JOIN `sieve_rules` r ON r.`id` = c.`rule_id`
SET c.`condition_type` = 'is', c.`condition_value` = 'X-Spam-Flag: YES'
WHERE r.`is_system`=1 AND r.`scope`='global' AND r.`rule_name`='Move spam to Spam folder'
  AND c.`condition_field`='header' AND c.`condition_type`='matches'
  AND c.`condition_value`='X-Spam-Status: Yes,*';

-- ---------------------------------------------------------------------
-- Stale OpenDMARC milter (#425). Some older installs carry an extra
-- inet:127.0.0.1:54321 entry next to the working inet:hermes_dmarc:54321.
-- Nothing listens there (OpenDMARC runs in hermes_dmarc), so every
-- connection logged a refused milter. The Postfix container drops it from
-- the live main.cf at start; this removes the row so an admin save does not
-- bring it back.
-- FRESH-INSTALL: n/a  hermes_install.sql seeds only inet:hermes_dmarc:54321
-- ---------------------------------------------------------------------
DELETE FROM `parameters`
WHERE `parameter` = 'inet:127.0.0.1:54321';

-- ---------------------------------------------------------------------
-- Mailbox delegates (#427). An administrator lets one mailbox open every
-- folder of another personal mailbox (full_access) and/or send as its
-- address (send_as).
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  creates the same table
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `mailbox_delegates` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `owner_username` varchar(255) NOT NULL,
  `delegate_username` varchar(255) NOT NULL,
  `full_access` tinyint(3) NOT NULL DEFAULT 0,
  `send_as` tinyint(3) NOT NULL DEFAULT 0,
  `created_at` datetime DEFAULT current_timestamp(),
  `modified_at` datetime DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_mailbox_delegate` (`owner_username`,`delegate_username`),
  KEY `idx_delegate_username` (`delegate_username`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- ---------------------------------------------------------------------
-- Funding and investment spam rules. Fifteen Message Rules that score
-- the phrases of unsolicited business-loan, merchant cash advance and
-- investment pitches. Each scores 1 to 3, so one phrase alone does not
-- make a message spam; a real pitch hits several. Skipped per rule when
-- a rule of that name already exists, so a host that added them by hand
-- keeps its own scores. post_upgrade.cfm writes them into local.cf and
-- restarts the mail filter.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  seeds the same 15 rules
-- ---------------------------------------------------------------------
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_PREAPPROVED_AMOUNT','body','Funding spam: pre-approved or qualified for a dollar amount','','/\\b(?:pre-?approved|pre-?qualified|qualif(?:y|ies|ied))\\s+(?:you\\s+)?for\\s+(?:a\\s+)?(?:[\\w ]{0,30}?\\s)?(?:of\\s+)?(?:up\\s+to\\s+)?\\$\\s?\\d[\\d,.]*\\s?(?:k|m|mm|million|thousand)?\\b/i',2.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_PREAPPROVED_AMOUNT');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_FAST_FUNDING','body','Funding spam: funds or cash promised within hours or next day','','/\\b(?:fund(?:s|ed|ing)?|capital|cash|money|wire)\\b[^.!?\\n]{0,60}?\\b(?:same[- ]day|next[- ]day|(?:with)?in\\s+(?:as\\s+little\\s+as\\s+)?(?:24|48|72|\\d{1,2}|one|two|three|a\\s+few)\\s+hours?|in\\s+as\\s+little\\s+as\\s+\\w+\\s+(?:hours?|days?))/i',2,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_FAST_FUNDING');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_RATE_TEASER','body','Funding spam: rates starting at or as low as a percentage','','/\\b(?:rates?|APR|interest|options)\\b[^.!?\\n]{0,30}?\\b(?:starting\\s+(?:at|from)|as\\s+low\\s+as)\\s+\\d{1,2}(?:\\.\\d{1,2})?\\s?%/i',1.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_RATE_TEASER');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_UNSECURED_FUNDING','body','Funding spam: unsecured working capital, loans or credit lines','','/\\bunsecured\\s+(?:business\\s+)?(?:working\\s+capital|funding|loans?|lines?\\s+of\\s+credit|financing)\\b/i',2,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_UNSECURED_FUNDING');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_MCA','body','Funding spam: merchant cash advance, revenue-based financing, factoring','','/\\b(?:merchant\\s+cash\\s+advances?|revenue[- ]based\\s+financing|invoice\\s+factoring)\\b/i',1.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_MCA');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_NO_COLLATERAL','body','Funding spam: no collateral, no credit check, bad credit OK','','/\\b(?:no\\s+collateral|no\\s+credit\\s+check|no\\s+personal\\s+guarantee|bad\\s+credit\\s+(?:ok|okay|accepted|welcome)|soft\\s+(?:credit\\s+)?pull)\\b/i',2,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_NO_COLLATERAL');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_LOAN_RANGE','body','Funding spam: loan amounts from one dollar figure to another','','/\\b(?:loan|funding|financing)\\s+amounts?\\s+(?:from|between|of)\\s+\\$\\s?[\\d,]+\\s?k?\\s+(?:up\\s+)?(?:to|and)\\s+\\$\\s?[\\d,]+/i',1.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_LOAN_RANGE');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_FINANCING_PROGRAMS','body','Funding spam: financing programs, financing review, owner application','','/\\b(?:(?:updated|new|several|our)\\s+financing\\s+programs|financing\\s+review|business\\s+financing\\s+department|securing\\s+funding\\s+for\\s+your\\s+business|owner\\s+application)\\b/i',1.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_FINANCING_PROGRAMS');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_FOLLOWUP_PRIOR','body','Funding spam: following up on our prior email','','/\\bfollowing\\s+up\\s+(?:on|from)\\s+(?:our|my)\\s+(?:prior|previous|last|earlier)\\s+(?:e-?mail|message)\\b/i',1,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_FOLLOWUP_PRIOR');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_SOFT_LOAN_TERMS','body','Funding spam: low annual interest or multi-year grace period','','/\\b(?:\\d(?:\\.\\d+)?\\s?%\\s+(?:annual|per\\s+annum|yearly)\\s+(?:interest|rate)|\\d+[- ]years?\\s+grace\\s+period|grace\\s+period\\s+of\\s+\\d+\\s+(?:years?|months?))/i',2,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_SOFT_LOAN_TERMS');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_PROJECT_FUNDING','body','Funding spam: investors interested in funding your project','','/\\b(?:investors?\\s+(?:is|are)\\s+(?:interested|looking)\\s+(?:in|to)\\s+(?:fund|financ|invest)|(?:debt|equity)\\s+financing\\s+for\\s+(?:your\\s+)?project|fund(?:ing)?\\s+viable\\s+(?:projects|businesses)|private\\s+investment\\s+firm)/i',3,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_PROJECT_FUNDING');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_CAPITAL_SEEK','body','Funding spam: capital to grow your business','','/\\b(?:businesses\\s+seeking\\s+(?:additional\\s+)?(?:capital|funding|financing)|(?:funding|financing|capital)\\s+to\\s+grow\\s+your\\s+business)\\b/i',2,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_CAPITAL_SEEK');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_CAPITAL_REFI','body','Funding spam: better terms on or consolidation of existing debt','','/\\b(?:more\\s+favorable\\s+terms\\s+on\\s+(?:your\\s+)?existing\\s+(?:financing|loans?|debt)|consolidate\\s+existing\\s+(?:obligations|debts?|loans?))\\b/i',1.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_CAPITAL_REFI');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_INVEST_GUARANTEE','body','Investment spam: guaranteed or risk-free returns','','/\\b(?:guaranteed\\s+(?:returns?|profits?|ROI|income)|risk[- ]free\\s+(?:investment|returns?)|risk[- ]free,?\\s+fully\\s+insured)\\b/i',3,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_INVEST_GUARANTEE');
INSERT INTO `message_rules` (`rule_name`,`rule_type`,`rule_desc`,`header`,`regex`,`score`,`applied`)
SELECT 'HSEG_FIN_INVEST_HIGH_YIELD','body','Investment spam: daily or monthly returns, passive income','','/\\b(?:(?:daily|weekly|monthly)\\s+returns?\\s+of\\s+\\d|\\d+\\s?%\\s+(?:daily|weekly|monthly)\\b|(?:private\\s+investment|passive\\s+income)\\s+opportunit(?:y|ies))/i',2.5,1
WHERE NOT EXISTS (SELECT 1 FROM `message_rules` WHERE `rule_name` = 'HSEG_FIN_INVEST_HIGH_YIELD');

-- ---------------------------------------------------------------------
-- Mail Import: calendars and contacts over CalDAV / CardDAV (#418).
-- Job options and per-run counters. NULL counters mean the run had no
-- calendar and contact part. dav_username / dav_password (encrypted like
-- source_password, deleted with it) are only set when the DAV login differs
-- from the mail login. dav_selection holds the calendars and address books
-- the administrator ticked or unticked, one "+path" or "-path" per line.
-- FRESH-INSTALL: covered-by config/database/hermes_install.sql  creates the same columns
-- ---------------------------------------------------------------------
ALTER TABLE mail_import_jobs
  ADD COLUMN IF NOT EXISTS dav_enabled TINYINT(3) NOT NULL DEFAULT 0 AFTER io_timeout,
  ADD COLUMN IF NOT EXISTS dav_url VARCHAR(512) DEFAULT NULL AFTER dav_enabled,
  ADD COLUMN IF NOT EXISTS carddav_url VARCHAR(512) DEFAULT NULL AFTER dav_url,
  ADD COLUMN IF NOT EXISTS dav_username VARCHAR(255) DEFAULT NULL AFTER carddav_url,
  ADD COLUMN IF NOT EXISTS dav_password TEXT DEFAULT NULL AFTER dav_username,
  ADD COLUMN IF NOT EXISTS dav_selection TEXT DEFAULT NULL AFTER dav_password;

ALTER TABLE mail_import_runs
  ADD COLUMN IF NOT EXISTS phase VARCHAR(8) NOT NULL DEFAULT 'mail' AFTER token,
  ADD COLUMN IF NOT EXISTS dav_token CHAR(32) DEFAULT NULL AFTER phase,
  ADD COLUMN IF NOT EXISTS calendars_found INT(11) DEFAULT NULL AFTER messages_after,
  ADD COLUMN IF NOT EXISTS events_created INT(11) DEFAULT NULL AFTER calendars_found,
  ADD COLUMN IF NOT EXISTS events_skipped INT(11) DEFAULT NULL AFTER events_created,
  ADD COLUMN IF NOT EXISTS events_failed INT(11) DEFAULT NULL AFTER events_skipped,
  ADD COLUMN IF NOT EXISTS addressbooks_found INT(11) DEFAULT NULL AFTER events_failed,
  ADD COLUMN IF NOT EXISTS contacts_created INT(11) DEFAULT NULL AFTER addressbooks_found,
  ADD COLUMN IF NOT EXISTS contacts_skipped INT(11) DEFAULT NULL AFTER contacts_created,
  ADD COLUMN IF NOT EXISTS contacts_failed INT(11) DEFAULT NULL AFTER contacts_skipped;

-- ---------------------------------------------------------------------
-- Version stamp -- MUST be the last statement (advances build_no so
-- the update orchestrator records this release as applied).
-- FRESH-INSTALL: n/a  the installer sets build_no directly for a fresh install
-- ---------------------------------------------------------------------
UPDATE system_settings SET value = 'v261130' WHERE parameter = 'build_no';
