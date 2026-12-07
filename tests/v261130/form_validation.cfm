<!DOCTYPE html>
<!---
Hermes SEG v261130 form-validation test page (browser).

NOT part of the console. Copy it into the admin console only for a test run
and delete it afterwards:

  cp tests/v261130/form_validation.cfm config/hermes/var/www/html/admin/2/
  open https://<console host>/admin/2/form_validation.cfm
  rm config/hermes/var/www/html/admin/2/form_validation.cfm

It runs in your signed-in admin session (the browser sends the cookies), so
no cookie copying is needed. Part 1 loads every changed admin page and checks
it renders without a Lucee error. Part 2 posts values each form must refuse
and checks the refusal message appears.

"Safe" cases change nothing even if a check were missing (they fail on a
missing record, or on a second check, before anything is saved). "Snapshot"
cases would save a test row if a check were missing: run them only on the Test
host before restoring its snapshot.
--->
<cfquery name="fvDomain" datasource="hermes">
SELECT id FROM domains ORDER BY (type='relay') DESC, id LIMIT 1
</cfquery>
<cfquery name="fvMbDomain" datasource="hermes">
SELECT id FROM domains WHERE type IN ('mailbox','hybrid') ORDER BY id LIMIT 1
</cfquery>
<cfquery name="fvMailbox" datasource="hermes">
SELECT id FROM mailboxes WHERE mailbox_type='user' ORDER BY id LIMIT 1
</cfquery>
<cfquery name="fvExt" datasource="hermes">
SELECT email FROM external_recipients ORDER BY id LIMIT 1
</cfquery>
<html lang="en">

<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes SEG | Form Validation Test</title>
  <cfinclude template="./inc/html_head.cfm" />
</head>

<body class="layout-fixed sidebar-expand-lg bg-body-tertiary">
<div class="app-wrapper">

  <cfinclude template="./inc/top_navbar.cfm" />
  <cfinclude template="./inc/main_sidebar.cfm" />

  <main class="app-main">
    <div class="app-content">
      <div class="container-fluid pt-3">

        <div class="card card-outline card-primary">
          <div class="card-header"><h3 class="card-title">v261130 Form Validation Test</h3></div>
          <div class="card-body">
            <p>Loads every changed admin page, then posts values each form must refuse and checks the refusal message. Runs in this browser session. Delete this page from <code>admin/2/</code> when done.</p>
            <div class="form-check mb-3">
              <input class="form-check-input" type="checkbox" id="fvSnap">
              <label class="form-check-label" for="fvSnap">Include snapshot cases (Test host only, before restoring its snapshot: a missing check would save a test row)</label>
            </div>
            <button type="button" class="btn btn-primary" id="fvRun" onclick="fvStart()">Run tests</button>
            <span class="ms-3 fw-bold" id="fvSummary"></span>
          </div>
        </div>

        <div class="card">
          <div class="card-body p-0">
            <table class="table table-sm table-striped mb-0">
              <thead><tr><th style="width:80px">Result</th><th>Test</th><th>Detail</th></tr></thead>
              <tbody id="fvResults"></tbody>
            </table>
          </div>
        </div>

        <div class="card">
          <div class="card-header"><h3 class="card-title">Not automated (check by hand)</h3></div>
          <div class="card-body">
            <ul class="mb-0">
              <li>Console Settings host name, Authentication Settings Duo keys (lockout risk)</li>
              <li>Email Server Settings TLS cipher list</li>
              <li>Mailbox Domains catch-all and Organization Information</li>
              <li>Edit Mailbox Personal Information fields and Timezone</li>
              <li>Relay Networks and SPF whitelist notes, Link Guard protected domains</li>
              <li>File uploads: Remote Auth and Directory Connection certificates and keys, Internal CA import, PFX and PGP key files</li>
              <li>User portal: Vacation subject, Sieve filter name, Signature (needs a portal user's session)</li>
            </ul>
          </div>
        </div>

      </div>
    </div>
  </main>

  <cfinclude template="./inc/main_footer.cfm" />

</div>

</body>

<cfoutput>
<script>
var FV = {
  domainId:   "#encodeForJavaScript(fvDomain.id)#",
  mbDomainId: "#encodeForJavaScript(fvMbDomain.id)#",
  mailboxId:  "#encodeForJavaScript(fvMailbox.id)#",
  extEmail:   "#encodeForJavaScript(fvExt.email)#"
};
</script>
</cfoutput>

<script>
(function () {
  var A = '/admin/2';
  var RUN = 'fv' + Math.floor(Date.now() / 1000);
  var NOID = '999999999';
  var PW = 'Fvtest-Pass-1234';
  var NL = '\n';

  var PAGES = [
    'add_internal_recipients','add_mailbox','view_antispam_maintenance','view_antivirus_settings',
    'view_arc_settings','view_attachment_hash_blocklist','view_authentication_settings','view_bcc_maps',
    'view_console_firewall','view_console_settings','view_create_ext_recipient','view_directory_connections',
    'view_dkim_settings','view_dmarc_settings','view_dns_resolver','view_domains','view_email_server_settings',
    'view_ext_rec_encryption','view_file_expressions','view_file_extensions','view_global_sender_block_allow',
    'view_internal_ca','view_internal_recipients','view_intrusion_prevention','view_linkguard','view_mail_import',
    'view_mailbox_domains','view_mailboxes','view_malware_feeds','view_message_rules','view_network_aliases',
    'view_network_block_allow','view_org_signatures','view_pgp_key_servers','view_rbl_configuration',
    'view_relay_host','view_relay_networks','view_remoteauth','view_score_overrides',
    'view_sender_recipient_block_allow','view_shared_mailboxes','view_sieve_rules','view_smtp_tls_settings',
    'view_spf_settings','view_svf_policies','view_system_certificates','view_system_settings','view_system_users'
  ];

  // [kind, description, expected text, path, {field: value}]
  var C = [];
  function c(kind, desc, expect, path, fields) { C.push({kind: kind, desc: desc, expect: expect, path: path, fields: fields}); }
  function skipNote(desc) { C.push({skip: desc}); }

  // Domains
  c('safe', 'domain add: Destination Address with a space', 'The Destination Address must be a host name', A + '/view_domains.cfm',
    {action: 'add_domain', domain_name: RUN + '.invalid', delivery_method: 'smtp', destination_address: 'mail host.domain.tld', destination_port: '25', destination_mx: 'maybe'});
  c('safe', 'domain add: Destination Username with a colon', 'The Destination Username cannot contain spaces', A + '/view_domains.cfm',
    {action: 'add_domain', domain_name: RUN + '.invalid', delivery_method: 'smtp', destination_address: 'mail.domain.tld', destination_port: '587', destination_mx: 'NO',
     destination_authentication: 'YES', destination_username: 'user:x', destination_password: 'a' + NL + 'b'});
  c('snapshot', 'domain add: Destination Password with a line break', 'The Destination Password cannot contain line breaks', A + '/view_domains.cfm',
    {action: 'add_domain', domain_name: RUN + '.invalid', delivery_method: 'smtp', destination_address: 'mail.domain.tld', destination_port: '587', destination_mx: 'NO',
     destination_authentication: 'YES', destination_username: 'user', destination_password: 'a' + NL + 'relay b'});
  if (FV.domainId) {
    c('safe', 'domain edit: Destination Address with a space', 'The Destination Address must be a host name', A + '/view_domains.cfm',
      {action: 'edit_domain', domain_id: FV.domainId, delivery_method: 'smtp', destination_address: 'mail host.domain.tld', destination_port: '25', destination_mx: 'maybe'});
  } else { skipNote('domain edit: no domain on this host'); }

  // Relay host
  c('safe', 'relay host: Outbound TLS Mode not in the list', 'The Outbound TLS Mode must be one of the listed options', A + '/view_relay_host.cfm',
    {action: 'save', relay_enabled: '1', relayhost: 'relay.domain.tld', relayhost_port: '587', relayhost_tls_mode: 'bogus', relay_authenticate: '1', relayhost_username: '', relayhost_password: ''});
  c('safe', 'relay host: Username with a colon', 'The Relay Host Username cannot contain spaces', A + '/view_relay_host.cfm',
    {action: 'save', relay_enabled: '1', relayhost: 'relay.domain.tld', relayhost_port: '587', relayhost_tls_mode: 'may', relay_authenticate: '1', relayhost_username: 'user:x', relayhost_password: 'a' + NL + 'b'});
  c('snapshot', 'relay host: Password with a line break', 'The Relay Host Password cannot contain line breaks', A + '/view_relay_host.cfm',
    {action: 'save', relay_enabled: '1', relayhost: 'relay.domain.tld', relayhost_port: '587', relayhost_tls_mode: 'may', relay_authenticate: '1', relayhost_username: 'user', relayhost_password: 'a' + NL + 'b'});

  // SPF, ARC, DKIM, DMARC, RBL
  c('snapshot', 'SPF settings: Debug Level 9', 'Missing required form fields.', A + '/view_spf_settings.cfm',
    {action: 'save_settings', spfenabled: '1', debuglevel: '9', testonly: '1', helo_reject: 'Fail', mail_from_reject: 'Fail', permerror_reject: 'False', temperror_defer: 'False'});
  c('snapshot', 'ARC settings: Mode x', 'The AuthservID must be empty or a host name', A + '/view_arc_settings.cfm',
    {action: 'save_settings', arc_mode: 'x'});
  c('safe', 'DKIM: note with HTML', 'cannot be longer than 255 characters or contain line breaks', A + '/view_dkim_settings.cfm',
    {action: 'add_entry', entry_type: 'domain', entries: 'not a domain!', note: '<b>x</b>'});
  c('safe', 'DMARC: note with HTML', 'cannot be longer than 255 characters or contain line breaks', A + '/view_dmarc_settings.cfm',
    {action: 'add_domain', domain: 'not a domain!', note: '<b>x</b>'});
  c('snapshot', 'RBL: text after the reply filter', 'The RBL entry is not valid', A + '/view_rbl_configuration.cfm',
    {action: 'add_entry', rbl_host: 'bl.' + RUN + '.invalid=127.0.0.2,x', rbl_weight: '1', rbl_type: 'dnsbl'});

  // Network and sender block/allow
  c('safe', 'network block/allow edit: action not Allow or Block', 'The action must be Allow or Block', A + '/view_network_block_allow.cfm',
    {action: 'edit_entry', edit_id: NOID, edit_sender: '192.0.2.1', edit_action: 'maybe', edit_note: ''});
  c('safe', 'network block/allow edit: note with HTML', 'cannot be longer than 255 characters or contain line breaks', A + '/view_network_block_allow.cfm',
    {action: 'edit_entry', edit_id: NOID, edit_sender: '192.0.2.1', edit_action: 'permit', edit_note: '<b>x</b>'});
  c('snapshot', 'antivirus whitelist: signature with a semicolon', 'entries were invalid', A + '/view_antivirus_settings.cfm',
    {action: 'Add AV Whitelist', whitelist: 'Fvtest.Bad;Sig'});
  c('safe', 'global sender edit: sender with a space', 'The sender must be a valid email address', A + '/view_global_sender_block_allow.cfm',
    {action: 'edit_entry', edit_id: NOID, edit_type: 'block', edit_sender: 'a b@domain.tld'});
  c('safe', 'global sender edit: type not block or allow', 'Invalid block/allow type specified', A + '/view_global_sender_block_allow.cfm',
    {action: 'edit_entry', edit_id: NOID, edit_type: 'maybe', edit_sender: 'a@domain.tld'});
  c('safe', 'sender/recipient edit: sender with a space', 'The Sender field must be a valid email address', A + '/view_sender_recipient_block_allow.cfm',
    {action: 'edit_entry', edit_recipient: 'nobody@' + RUN + '.invalid', edit_original_sender: 'old@' + RUN + '.invalid', edit_sender: 'a b', edit_type: 'BLOCK'});

  // DNS resolver, malware feeds
  c('safe', 'DNS resolver: TXT value with a double quote', 'is not valid for a TXT record', A + '/view_dns_resolver.cfm',
    {action: 'add_local_record', local_hostname: RUN + '.domain.tld', local_type: 'TXT', local_value: 'a"b', local_description: '<b>x</b>'});
  c('safe', 'malware feeds: prefix with a line break', 'Prefix must be an http', A + '/view_malware_feeds.cfm',
    {action: 'add_feed', section_name: RUN + '_feed', display_name: 'Fvtest', feed_prefix: 'https://feed.domain.tld/' + NL + 'on_update_exec = id', feed_integrity_check: 'bogus'});

  // Spam filtering
  c('safe', 'spam settings: subject tag with an apostrophe', 'The spam subject tag can be up to 64 characters', A + '/view_antispam_maintenance.cfm',
    {action: 'save_settings', sa_spam_subject_tag: "***SPAM'***", final_virus_destiny: 'die'});
  c('safe', 'spam settings: final destiny not Discard or Bounce', 'Each final destiny must be Discard or Bounce', A + '/view_antispam_maintenance.cfm',
    {action: 'save_settings', sa_spam_subject_tag: '***SPAM***', final_virus_destiny: 'die', bayes_auto_learn: '1', bayes_auto_learn_threshold_spam: ''});
  c('safe', 'message rules: regex with a line break', 'The Regex field can be up to 250 characters', A + '/view_message_rules.cfm',
    {action: 'add_rule', rule_name: 'FVTEST_' + RUN, rule_type: 'body', regex: '/fvtest/' + NL + 'score X 100', rule_desc: 'Test', score: ''});
  c('safe', 'message rules: description with HTML', 'The Description can be up to 255 characters', A + '/view_message_rules.cfm',
    {action: 'add_rule', rule_name: 'FVTEST_' + RUN, rule_type: 'body', regex: '/fvtest/', rule_desc: '<b>x</b>', score: ''});
  c('safe', 'file expressions: pattern with a single quote', 'Pattern not allowed', A + '/view_file_expressions.cfm',
    {action: 'add_entries', entries: "fvtest'x <b>x</b>"});
  c('snapshot', 'file extensions: description with HTML', 'Description too long or contains one of', A + '/view_file_extensions.cfm',
    {action: 'add_entries', entries: '.' + RUN + ' <b>x</b>'});
  c('safe', 'score overrides: test name with a hyphen', 'The Test Name may only contain letters, numbers and underscores', A + '/view_score_overrides.cfm',
    {action: 'add', parameter: 'FV-' + RUN, value: ''});
  c('snapshot', 'spam/virus policy: Yes/No flag X', 'Each Yes/No option must be Yes or No', A + '/view_svf_policies.cfm',
    {action: 'add_policy', policy_name: 'fvtest ' + RUN, spam_tag2_level: '5', spam_kill_level: '10', banned_rulenames: 'NOSUCHRULE',
     virus_lover: 'X', spam_lover: 'N', banned_files_lover: 'N', bad_header_lover: 'N', bypass_virus_checks: 'N', bypass_spam_checks: 'N',
     bypass_banned_checks: 'N', bypass_header_checks: 'N', warnbannedrecip: 'N', warnvirusrecip: 'N', warnbadhrecip: 'N'});

  // Intrusion prevention, network aliases
  c('safe', 'intrusion prevention: unban with a bad jail name', 'invalid jail name', A + '/view_intrusion_prevention.cfm',
    {action: 'manual_unban', unban_ips: '192.0.2.1|x y'});
  c('safe', 'intrusion prevention: whitelist description with HTML', 'The description cannot be longer than 255 characters', A + '/view_intrusion_prevention.cfm',
    {action: 'add_whitelist', whitelist_description: '<b>x</b>', whitelist_ip: ''});
  c('safe', 'network aliases: description with HTML', 'The Name (up to 128 characters) and Description', A + '/view_network_aliases.cfm',
    {action: 'add_alias', alias_name: 'fvtest_' + RUN, alias_description: '<b>x</b>', source_type: 'spf', source_value: '-f /etc/passwd'});

  // Descriptions and notes
  c('snapshot', 'BCC maps: description with HTML', 'The Description cannot be longer than 255 characters', A + '/view_bcc_maps.cfm',
    {action: 'add_bcc', address: 'fvtest@' + RUN + '.invalid', bcc_type: 'sender', bcc_to: 'copy@' + RUN + '.invalid', description: '<b>x</b>'});
  c('safe', 'attachment hash blocklist: description with HTML', 'The Description cannot be longer than 255 characters', A + '/view_attachment_hash_blocklist.cfm',
    {action: 'add_hash', sha256: 'nothex', description: '<b>x</b>'});
  c('snapshot', 'SMTP TLS policy: note with HTML', 'The Note cannot be longer than 255 characters', A + '/view_smtp_tls_settings.cfm',
    {action: 'add_domain', domain: RUN + '.invalid', domain_note: '<b>x</b>'});
  c('snapshot', 'PGP key servers: note with HTML', 'The Note can be at most 255 characters', A + '/view_pgp_key_servers.cfm',
    {action: 'add', keyserver: 'keys.' + RUN + '.invalid', note: '<b>x</b>'});

  // Console firewall
  c('safe', 'console firewall edit: Allow to Hermes Admin = maybe', 'Missing required form fields.', A + '/view_console_firewall.cfm',
    {action: 'editip', ip_id: NOID, ip_address: '192.0.2.1', ip_hermesadmin: 'maybe', ip_ciphermailadmin: 'yes', ip_note: ''});
  c('safe', 'console firewall edit: note with HTML', 'The Note can be at most 255 characters', A + '/view_console_firewall.cfm',
    {action: 'editip', ip_id: NOID, ip_address: '192.0.2.1', ip_hermesadmin: 'yes', ip_ciphermailadmin: 'yes', ip_note: '<b>x</b>'});

  // Identity
  c('safe', 'Remote Auth mapping: server address with a space', 'The Server Address is not valid', A + '/view_remoteauth.cfm',
    {action: 'add_mapping', domain_name: RUN + '.invalid', server_address: 'ldap host.domain.tld', server_port: '389', remote_dn_pattern: ''});
  c('safe', 'system users: RemoteAuth domain that is not a mapping', 'is not a configured, enabled RemoteAuth mapping', A + '/view_system_users.cfm',
    {action: 'createuser', username: 'fvtest-' + RUN, email: 'fvtest@' + RUN + '.invalid', first_name: 'Fv', last_name: 'Test',
     access_control: 'bogus', password: PW, auth_type: 'remote', remoteauth_domain: 'nosuch.' + RUN + '.invalid'});
  if (FV.mbDomainId) {
    c('safe', 'add mailbox: Timezone not in the list', 'The Timezone is not valid', A + '/add_mailbox.cfm',
      {action: 'add_mailbox', username: 'fvtest-' + RUN, domain_id: FV.mbDomainId, quota_gb: '1', display_name: 'Fv Test', timezone: 'Mars/Base', reports: 'MAYBE'});
    c('safe', 'add mailbox: Display Name with HTML', 'Display Name, First Name and Last Name cannot contain', A + '/add_mailbox.cfm',
      {action: 'add_mailbox', username: 'fvtest-' + RUN, domain_id: FV.mbDomainId, quota_gb: '1', display_name: 'Test <b>Bold</b>', reports: 'MAYBE'});
  } else { skipNote('add mailbox: no mailbox domain on this host'); }
  if (FV.mailboxId) {
    c('safe', 'edit mailbox: Display Name with a double quote', 'Display Name and the Personal Information fields cannot contain', A + '/view_mailboxes.cfm',
      {action: 'edit_mailbox', mailbox_id: FV.mailboxId, edit_display_name: 'a"b', edit_reports: 'MAYBE'});
    c('snapshot', 'mailbox app passwords: label with HTML', 'Label is required, must be 100 characters or less', A + '/view_mailbox_app_passwords.cfm?mailbox_id=' + encodeURIComponent(FV.mailboxId),
      {action: 'create', mailbox_id: FV.mailboxId, label: '<x>'});
  } else { skipNote('edit mailbox and app passwords: no user mailbox on this host'); }
  c('safe', 'shared mailbox: Display Name with a double quote', 'Display name cannot contain these characters', A + '/view_shared_mailboxes.cfm',
    {action: 'add_shared_mailbox', address_prefix: 'fvtest-' + RUN, domain_id: NOID, display_name: 'a"b'});
  c('safe', 'directory connection: object class with a space', 'The object class must be a single LDAP class name', A + '/view_directory_connections.cfm',
    {action: 'add', entry_name: 'fvtest ' + RUN, provider: 'ldap', server_address: 'ldap.domain.tld', base_dn: 'dc=domain,dc=tld',
     object_class: 'a b', mail_attribute: 'a b', bind_password: 'a' + NL + 'b'});

  // Link Guard, CAPTCHA, certificates
  c('safe', 'Link Guard: Redirect Base URL over http', 'Redirect Base URL must be an', A + '/view_linkguard.cfm',
    {lg_action: 'save_settings', redirect_base_url: 'http://x', action_suspicious: 'bogus', action_malicious: 'bogus'});
  c('snapshot', 'CAPTCHA: site key with a space', 'CAPTCHA Site Keys and Secret Keys can only contain', A + '/view_system_settings.cfm',
    {action: 'save_captcha', captcha_provider: 'builtin', hcaptcha_site_key: 'abc def ghij'});
  c('safe', 'CSR: Country Code of three letters', 'The Country Code must be exactly 2 letters', A + '/view_system_certificates.cfm',
    {action: 'generatecsr', country: 'USA', state: 'Some#State', locality: 'City', organization: 'Org', department: 'IT',
     encryption: '2048', algorithm: 'sha256', commonname: RUN + '.domain.tld'});
  c('safe', 'certificate import: certificate that is not PEM', 'The Certificate field must contain a PEM certificate', A + '/view_system_certificates.cfm',
    {action: 'importcertificate', certificate_name: 'fvtest_' + RUN, certificate: 'not a certificate', chain: 'not a chain', key: 'not a key'});

  // Mail import
  c('safe', 'mail import: Exclude Folders with a tab', 'Exclude Folders can be at most 4000 characters', A + '/view_mail_import.cfm',
    {action: 'add_import', source_host: 'imap.domain.tld', source_port: '993', source_ssl: 'imaps', source_username: 'user',
     source_password: PW, mailbox_id: NOID, mode: 'once', exclude_folders: 'Junk\tFolder'});

  // Encryption: external recipients
  if (FV.extEmail) {
    var ee = encodeURIComponent(FV.extEmail);
    c('safe', 'external S/MIME create: passwords do not match', 'Passwords do not match', A + '/view_ext_add_smime_cert.cfm?email=' + ee,
      {action: 'create_cert', ca: '1', validity: '99', encryption: '4096', algorithm: 'sha512', password1: PW, password2: PW + 'x'});
    c('snapshot', 'external PGP create: Key Size 1024', 'Please choose a Key Size from the list', A + '/view_ext_add_pgp_keyring.cfm?email=' + ee,
      {action: 'create_keyring', realname: 'Fvtest', encryption: '1024', password1: PW, password2: PW});
  } else { skipNote('external S/MIME and PGP create: no external recipient on this host'); }
  c('safe', 'create external recipient: Password Length 99', 'Please choose a Password Length from the list', A + '/view_create_ext_recipient.cfm',
    {action: 'create', ext_email: 'fvtest@' + RUN + '.invalid', encryption_mode: 'pdf_mandatory', pdf_mode: 'backtosender', pdf_password_length: '99', pdf_password_age: '1'});
  c('safe', 'create external recipient: backtick in the address', 'Invalid email address format', A + '/view_create_ext_recipient.cfm',
    {action: 'create', ext_email: 'fv`id`@domain.tld', encryption_mode: 'bogus'});
  c('safe', 'external recipients: PDF password reset for an unlisted address', 'is not one of the external recipients listed on this page', A + '/view_ext_rec_encryption.cfm',
    {action: 'reset_pdf_password', pdf_email: 'nobody@' + RUN + '.invalid', pdf_password1: PW, pdf_password2: PW});

  // Global Sieve rules
  c('safe', 'sieve rules (admin): rule name with HTML', 'Rule name cannot be blank, longer than 255 characters', A + '/view_sieve_rules.cfm',
    {action: 'add_rule', rule_name: '<b>x</b>'});

  // ---- runner -------------------------------------------------------------
  var LUCEE_ERR = /lucee\.runtime|Lucee [0-9]+\.[0-9]|malicious activity has been detected|session is unauthorized|cookie header does NOT exist|session cookie missing or malformed/i;
  var pass = 0, fail = 0, skip = 0;

  function esc(s) { return String(s).replace(/[&<>"']/g, function (ch) { return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]; }); }
  function row(result, desc, detail) {
    var cls = result === 'PASS' ? 'text-success' : (result === 'FAIL' ? 'text-danger' : 'text-secondary');
    if (result === 'PASS') pass++; else if (result === 'FAIL') fail++; else skip++;
    var tr = document.createElement('tr');
    tr.innerHTML = '<td class="fw-bold ' + cls + '">' + result + '</td><td>' + esc(desc) + '</td><td class="small">' + esc(detail || '') + '</td>';
    document.getElementById('fvResults').appendChild(tr);
    document.getElementById('fvSummary').textContent = 'Passed: ' + pass + '  Failed: ' + fail + '  Skipped: ' + skip;
  }
  function alertText(html) {
    var d = new DOMParser().parseFromString(html, 'text/html');
    var a = d.querySelector('.alert-danger, .alert-warning, .alert-success');
    return a ? a.textContent.replace(/\s+/g, ' ').trim().slice(0, 200) : '';
  }
  function onAdmin(url) { return url.indexOf(location.origin + A + '/') === 0; }

  async function load(path, fields) {
    var opt = {credentials: 'same-origin', redirect: 'follow'};
    if (fields) {
      opt.method = 'POST';
      opt.body = new URLSearchParams(fields);
    }
    var r = await fetch(path, opt);
    return {status: r.status, url: r.url, text: await r.text()};
  }

  window.fvStart = async function () {
    var btn = document.getElementById('fvRun');
    btn.disabled = true;
    document.getElementById('fvResults').innerHTML = '';
    pass = fail = skip = 0;
    var snap = document.getElementById('fvSnap').checked;
    try {
      for (var i = 0; i < PAGES.length; i++) {
        var p = PAGES[i];
        try {
          var r = await load(A + '/' + p + '.cfm');
          if (r.status === 200 && onAdmin(r.url) && !LUCEE_ERR.test(r.text)) row('PASS', 'page renders: ' + p);
          else row('FAIL', 'page renders: ' + p, 'HTTP ' + r.status + ' at ' + r.url.split('?')[0] + ' ' + alertText(r.text));
        } catch (e) { row('FAIL', 'page renders: ' + p, String(e)); }
      }
      for (var j = 0; j < C.length; j++) {
        var t = C[j];
        if (t.skip) { row('SKIP', t.skip); continue; }
        if (t.kind === 'snapshot' && !snap) { row('SKIP', t.desc, 'snapshot case'); continue; }
        try {
          var s = await load(t.path, t.fields);
          if (s.status === 200 && onAdmin(s.url) && s.text.indexOf(t.expect) !== -1) row('PASS', t.desc);
          else row('FAIL', t.desc, 'expected "' + t.expect + '"; got HTTP ' + s.status + ' at ' + s.url.split('?')[0] + ': ' + alertText(s.text));
        } catch (e) { row('FAIL', t.desc, String(e)); }
      }
    } finally {
      btn.disabled = false;
    }
  };
})();
</script>

</html>
