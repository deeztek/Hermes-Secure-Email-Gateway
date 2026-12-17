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
-- Version stamp -- MUST be the last statement (advances build_no so
-- the update orchestrator records this release as applied).
-- FRESH-INSTALL: n/a  the installer sets build_no directly for a fresh install
-- ---------------------------------------------------------------------
UPDATE system_settings SET value = 'v261214' WHERE parameter = 'build_no';
