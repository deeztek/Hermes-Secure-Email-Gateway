<!DOCTYPE html>

<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Community Edition.

    Hermes Secure Email Gateway Community Edition is free software: you can redistribute it and/or modify
    it under the terms of the GNU Affero General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    Hermes Secure Email Gateway Community Edition is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU Affero General Public License
    along with Hermes Secure Email Gateway Community Edition.  If not, see <https://www.gnu.org/licenses/agpl.html>.
--->

<html lang="en">

<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes SEG | Email Server - Domains</title>
  <cfinclude template="./inc/html_head.cfm" />
</head>

<body class="layout-fixed sidebar-expand-lg bg-body-tertiary">
<div class="app-wrapper">

  <cfinclude template="./inc/top_navbar.cfm" />
  <cfinclude template="./inc/main_sidebar.cfm" />

  <main class="app-main">
    <div class="content-header">
      <div class="container-fluid">
        <div class="row mb-2">
          <div class="col-sm-6">
            <h1 class="m-0">Email Server - Domains</h1>
          </div>
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="index.cfm">Home</a></li>
              <li class="breadcrumb-item">Email Server</li>
              <li class="breadcrumb-item active">Domains</li>
            </ol>
          </div>
        </div>
      </div>
    </div>

    <div class="app-content">
      <div class="container-fluid">

<cfparam name="m" default="0">
<cfparam name="action" default="">

<cfif StructKeyExists(session, "m") AND session.m is not "">
  <cfset m = session.m>
</cfif>
<cfif StructKeyExists(form, "action") AND form.action is not "">
  <cfset action = form.action>
</cfif>

<!--- ACTION HANDLERS --->
<cfif action is "add_mailbox_domain">
  <cfinclude template="./inc/mailbox_domain_add_action.cfm">
<cfelseif action is "edit_mailbox_domain">
  <cfinclude template="./inc/mailbox_domain_edit_action.cfm">
<cfelseif action is "delete_mailbox_domain">
  <cfinclude template="./inc/mailbox_domain_delete_action.cfm">
</cfif>

<!--- Edition check --->
<cfset isPro = isDefined("session.edition") AND session.edition EQ "Pro">

<!--- Get all mailbox-hosting domains joined with cert binding + DKIM status --->
<cfquery name="getmailboxdomains" datasource="hermes">
  SELECT d.id AS domain_id, d.domain, d.type AS domain_type,
         d.default_quota_mb, d.catchall_mailbox,
         d.nextcloud_enabled, d.nextcloud_group,
         d.enforce_mfa,
         md.mailbox_certificate,
         sc.friendly_name AS cert_friendly_name,
         sc.type AS cert_type,
         sc.file_name AS cert_file_name,
         COALESCE(dks.dkim_active, 0) AS dkim_active,
         COALESCE(dks.dkim_total, 0) AS dkim_total,
         COALESCE(sanstats.san_total, 0) AS san_total,
         COALESCE(sanstats.san_ip_verified, 0) AS san_ip_verified,
         COALESCE(sanstats.san_dns_verified, 0) AS san_dns_verified,
         COALESCE(sanstats.san_checked, 0) AS san_checked
  FROM domains d
  LEFT JOIN mailbox_domains md ON md.domain = d.domain
  LEFT JOIN system_certificates sc ON sc.id = md.mailbox_certificate
  LEFT JOIN (
    SELECT domain,
           SUM(CASE WHEN enabled = '1' THEN 1 ELSE 0 END) AS dkim_active,
           COUNT(*) AS dkim_total
    FROM dkim_sign
    GROUP BY domain
  ) dks ON dks.domain = d.domain
  LEFT JOIN (
    SELECT SUBSTRING_INDEX(subdomain, '.', -2) AS san_domain,
           COUNT(*) AS san_total,
           SUM(CASE WHEN ip = 'YES' THEN 1 ELSE 0 END) AS san_ip_verified,
           SUM(CASE WHEN dns = 'YES' THEN 1 ELSE 0 END) AS san_dns_verified,
           SUM(CASE WHEN ip_result_msg IS NOT NULL AND ip_result_msg <> '' THEN 1 ELSE 0 END) AS san_checked
    FROM mailbox_sans
    WHERE mailbox_domain = '1'
    GROUP BY SUBSTRING_INDEX(subdomain, '.', -2)
  ) sanstats ON sanstats.san_domain = d.domain
  <!--- Hybrid domains (relay domains that also host mailboxes, #290) are
       listed here too so their mailbox settings (org details, signatures,
       quota, Nextcloud, MFA, certificate) can be edited. They are deleted
       from Relay Domains, not here. --->
  WHERE d.type IN ('mailbox', 'hybrid')
  ORDER BY d.domain ASC
</cfquery>

<!--- Get all certificates usable for mailbox SAN binding (#248 + #252).
     Includes real SAN certs (san='1') AND any system-flagged certs
     (system=1, or matched defensively by file_name when the column
     doesn't exist yet -- see inc/get_system_cert_ids.cfm). ORDER BY
     puts real SAN certs first so the placeholder isn't the default.
     The placeholder row is visually marked in the dropdown render
     using systemCertIds membership. --->
<cfinclude template="./inc/get_system_cert_ids.cfm">
<cfquery name="getCerts" datasource="hermes">
  SELECT id, friendly_name, domain_name, type, file_name, san
  FROM system_certificates
  WHERE san = '1'
  <cfif systemCertIds NEQ "">
    OR id IN (<cfqueryparam cfsqltype="cf_sql_integer" list="yes" value="#systemCertIds#">)
  </cfif>
  ORDER BY san DESC, friendly_name ASC
</cfquery>

<!--- Get SAN prefixes for DNS guidance --->
<cfquery name="getSanPrefixes" datasource="hermes">
    SELECT san FROM additional_sans ORDER BY san ASC
</cfquery>

<!--- Get console host for DNS guide --->
<cfquery name="getConsoleHost" datasource="hermes">
    SELECT value2 FROM parameters2 WHERE module = 'console' AND parameter = 'console.host'
</cfquery>
<cfset consoleHost = getConsoleHost.value2>

<cfset session.m = "">

<!--- ALERTS --->
<cfif m is "1">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Mailbox domain added successfully. Certificate validation will run on the next scheduled cycle (every 30 minutes).
  </div>
  <cfif StructKeyExists(session, "added_domain") AND session.added_domain NEQ "">
  <div class="alert alert-info alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fas fa-info-circle"></i> DNS Records Required</h4>
    <p>Create DNS A or CNAME records pointing to your server's public IP address for:</p>
    <cfoutput>
    <ul class="mb-2">
      <li><code>autoconfig.#session.added_domain#</code></li>
      <li><code>autodiscover.#session.added_domain#</code></li>
    </ul>
    <cfif getSanPrefixes.recordcount GT 2>
    <p class="mb-2">Plus <strong>#getSanPrefixes.recordcount - 2#</strong> additional SAN prefix(es) from <a href="view_mailbox_sans.cfm">SAN Management</a>.</p>
    </cfif>
    </cfoutput>
    <p class="mb-0"><small>Validation runs every 30 minutes. Check the <strong>Cert Status</strong> column below for progress. Details are available in <a href="view_system_certificates.cfm">System Certificates</a>.</small></p>
  </div>
  <cfset session.added_domain = "">
  </cfif>
</cfif>
<cfif m is "2">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Mailbox domain updated successfully.
  </div>
</cfif>
<cfif m is "3">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Mailbox domain deleted successfully.
  </div>
</cfif>
<cfif m is "10">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The Domain Name field cannot be empty.
  </div>
</cfif>
<cfif m is "11">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The Domain Name is not a valid domain.
  </div>
</cfif>
<cfif m is "12">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    This domain already exists (as a relay or mailbox domain). Delete the existing entry first.
  </div>
</cfif>
<cfif m is "13">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Please select a valid SAN certificate.
  </div>
</cfif>
<cfif m is "21">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The Catch-All Mailbox must be blank or a single e-mail address.
  </div>
</cfif>
<cfif m is "22">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Organization Information was not saved. Organization Name and Address cannot contain <code>&lt; &gt; &quot; ` $ \</code>; Phone can contain only digits, spaces and + ( ) . - / x; Website must start with http:// or https://.
  </div>
</cfif>
<cfif m is "15">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Default Mailbox Quota must be a positive number (MB).
  </div>
</cfif>
<cfif m is "16">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Cannot Delete</h4>
    <cfoutput>This domain has <strong><cfif StructKeyExists(session, "m_detail")>#session.m_detail#<cfelse>existing</cfif></strong> mailbox(es). Delete all mailboxes under this domain first in <a href="view_mailboxes.cfm">Email Server &gt; Mailboxes</a>.</cfoutput>
  </div>
  <cfset session.m_detail = "">
</cfif>
<cfif m is "17">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Cannot Delete</h4>
    <cfoutput>This domain has <strong><cfif StructKeyExists(session, "m_detail")>#session.m_detail#<cfelse>existing</cfif></strong> recipient(s). Delete all recipients under this domain first.</cfoutput>
  </div>
  <cfset session.m_detail = "">
</cfif>
<cfif m is "18">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Cannot Delete</h4>
    <cfoutput>This domain has <strong><cfif StructKeyExists(session, "m_detail")>#session.m_detail#<cfelse>existing</cfif></strong> alias(es). Delete all aliases under this domain first in <a href="view_mailbox_aliases.cfm">Email Server &gt; Aliases</a>.</cfoutput>
  </div>
  <cfset session.m_detail = "">
</cfif>
<cfif m is "20">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Missing required form fields.
  </div>
</cfif>

<!--- Orphan certificate notice after deletion --->
<cfif StructKeyExists(session, "orphan_cert_id") AND IsNumeric(session.orphan_cert_id)>
<cfoutput>
<div class="alert alert-info alert-dismissible">
  <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
  <h5 class="alert-heading"><i class="fas fa-info-circle"></i> Orphaned Certificate</h5>
  <p class="mb-1">
    Certificate <strong>#encodeForHTML(session.orphan_cert_name)#</strong>
    (#encodeForHTML(session.orphan_cert_type)#) is no longer bound to any mailbox domain.
  </p>
  <p class="mb-0 small">
    You may delete it via <a href="view_system_certificates.cfm">System Certificates</a>.
    <cfif session.orphan_cert_type IS "Acme">
    <strong>Note:</strong> Let's Encrypt limits <em>duplicate</em> certificates to 5 per week.
    If you may need this exact SAN set again soon, keep the cert.
    </cfif>
  </p>
</div>
</cfoutput>
<cfset session.orphan_cert_id = "">
<cfset session.orphan_cert_name = "">
<cfset session.orphan_cert_type = "">
</cfif>

<!-- ADD MAILBOX DOMAIN CARD -->
<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-plus-circle"></i> Add Mailbox Domain</h3>
  </div>
  <div class="card-body">

    <p class="text-muted">
      Mailbox domains host local Dovecot mailboxes. Mail for these domains is delivered via
      <code>lmtp:[hermes_dovecot]:24</code> after content scanning. Each domain requires a SAN
      certificate covering the system SAN prefixes (<code>autodiscover.</code>,
      <code>autoconfig.</code>) plus any additional prefixes you've added to
      <code>additional_sans</code> for client auto-configuration.
    </p>

    <div class="alert alert-warning">
      <h5><i class="icon fas fa-exclamation-triangle"></i> DNS Setup Required</h5>
      <p>Before adding a domain, ensure DNS A or CNAME records pointing to your server's public IP address exist for at minimum:</p>
      <ul class="mb-2">
        <li><code>autoconfig.<strong>yourdomain.com</strong></code> (email client auto-configuration)</li>
        <li><code>autodiscover.<strong>yourdomain.com</strong></code> (email client auto-discovery)</li>
      </ul>
      <cfoutput>
      <cfif getSanPrefixes.recordcount GT 2>
      <p class="mb-2">Plus <strong>#getSanPrefixes.recordcount - 2#</strong> additional SAN prefix(es) configured in <a href="view_mailbox_sans.cfm">SAN Management</a>. All SAN prefixes require DNS records.</p>
      </cfif>
      </cfoutput>
      <p class="mb-0"><small>DNS records are required for both Let's Encrypt validation <strong>and</strong> for email clients to reach the services behind each subdomain.</small></p>
    </div>

    <!-- ADD MAILBOX DOMAIN FORM -->
    <form method="post" autocomplete="off" class="mb-4" id="addMailboxDomainForm">
      <input type="hidden" name="action" value="add_mailbox_domain">

      <div class="row">
        <div class="col-md-4">
          <div class="mb-3">
            <label class="form-label"><strong>Domain Name</strong></label>
            <input type="text" class="form-control" name="domain_name" placeholder="example.com" maxlength="255" required>
          </div>
        </div>
        <div class="col-md-3">
          <div class="mb-3">
            <label class="form-label"><strong>Default Quota (GB)</strong></label>
            <input type="number" class="form-control" name="default_quota_gb" value="5" min="0.5" max="1024" step="0.5" required>
          </div>
        </div>
        <div class="col-md-5">
          <div class="mb-3">
            <label class="form-label"><strong>Catch-All Mailbox</strong></label>
            <input type="text" class="form-control" name="catchall_mailbox" placeholder="postmaster@example.com (optional)">
          </div>
        </div>
      </div>

      <!-- SAN CERTIFICATE SELECTION -->
      <label class="form-label"><strong>SAN Certificate</strong></label>

      <div class="card mb-2 border-success">
        <div class="card-body py-2">
          <div class="form-check">
            <input class="form-check-input" type="radio" name="cert_mode" value="auto"
                   id="add_cert_mode_auto" checked>
            <label class="form-check-label w-100" for="add_cert_mode_auto">
              <strong>Auto-managed (Let's Encrypt)</strong>
            </label>
            <p class="text-muted small mb-0 mt-1 ms-4">
              System creates SANs, validates IP+DNS, requests cert, and auto-renews &mdash; zero maintenance.
            </p>
          </div>
        </div>
      </div>

      <div class="card mb-3">
        <div class="card-body py-2">
          <div class="form-check">
            <input class="form-check-input" type="radio" name="cert_mode" value="existing"
                   id="add_cert_mode_existing">
            <label class="form-check-label w-100" for="add_cert_mode_existing">
              <strong>Use existing certificate</strong>
            </label>
            <div class="ms-4 mt-2">
              <select class="form-select" name="cert_id" id="add_cert_id">
                <option value="">-- Select certificate --</option>
                <cfoutput query="getCerts">
                <cfif ListFind(systemCertIds, id) GT 0>
                  <option value="#id#">#encodeForHTMLAttribute(friendly_name)# &mdash; TEMPORARY PLACEHOLDER (replace before production)</option>
                <cfelse>
                  <option value="#id#">#encodeForHTMLAttribute(friendly_name)# (#type#<cfif Len(domain_name)> - #encodeForHTMLAttribute(domain_name)#</cfif>)</option>
                </cfif>
                </cfoutput>
              </select>
              <small class="text-muted">
                For production, <strong>only SAN-enabled certificates should be used</strong>
                &mdash; the cert must cover <code>autoconfig.&lt;domain&gt;</code> and
                <code>autodiscover.&lt;domain&gt;</code> (plus any custom prefixes in
                <a href="view_mailbox_sans.cfm">SAN Management</a>) or mailbox clients will
                fail TLS during account setup.
                <br>
                The <strong>System Bootstrap Certificate</strong> can be selected as a
                <strong>placeholder</strong> while you generate or obtain a real SAN cert
                via <a href="view_system_certificates.cfm">System Certificates</a>. It
                unblocks the mailbox-domain setup but mail clients <strong>will not be
                able to connect</strong> (CN=localhost, no SANs) until you swap in a
                real cert.
              </small>
            </div>
          </div>
        </div>
      </div>

      <div class="form-check form-switch mb-2">
        <input class="form-check-input" type="checkbox" name="nextcloud_enabled" id="add_nextcloud_enabled" value="1">
        <label class="form-check-label" for="add_nextcloud_enabled">
          <strong>Enable Nextcloud webmail for this domain</strong>
        </label>
      </div>

      <div class="form-check form-switch mb-3">
        <input class="form-check-input" type="checkbox" name="enforce_mfa" id="add_enforce_mfa" value="1">
        <label class="form-check-label" for="add_enforce_mfa">
          <strong>Require Two-Factor Authentication for this domain</strong>
        </label>
      </div>

      <div class="alert alert-info py-2 mb-3 small">
        <i class="fas fa-info-circle me-1"></i>
        <strong>Optional settings available after creation.</strong>
        Click <em>Edit</em> on the domain row below to control whether users can manage their own email signatures<cfif isPro>, and to add organization information (name, phone, address, website) for signature placeholder substitution</cfif>.
      </div>

      <div class="row">
        <div class="col-12 text-md-end">
          <button type="submit" class="btn btn-primary">
            <i class="fas fa-plus"></i> Add Domain
          </button>
        </div>
      </div>
    </form>

  </div>
</div>

<!-- MAILBOX DOMAINS LIST CARD -->
<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-inbox"></i> Mailbox Domains</h3>
  </div>
  <div class="card-body">

    <!-- DOMAINS TABLE -->
    <table id="mailboxDomainsTable" class="table table-striped table-bordered" style="width:100%">
      <thead>
        <tr>
          <th>Domain</th>
          <th>Certificate</th>
          <th>Cert Status</th>
          <th>Default Quota</th>
          <th>Catch-All</th>
          <th>Nextcloud</th>
          <th>2FA</th>
          <th>DKIM</th>
          <th>Actions</th>
        </tr>
      </thead>
      <tbody>
        <cfoutput query="getmailboxdomains">
          <tr>
            <td><strong>#encodeForHTML(domain)#</strong><cfif domain_type EQ "hybrid"><br><span class="badge bg-info text-dark" title="Some recipients on this domain have mailboxes on this server; the rest are relayed. Delete or change relaying on Relay Domains.">Hybrid</span></cfif></td>
            <td>
              <cfif Len(cert_friendly_name)>
                <a href="view_system_certificates.cfm" title="View certificate details">#encodeForHTML(cert_friendly_name)#</a>
                <cfif cert_type IS "Acme">
                  <span class="badge bg-info ms-1">Auto (LE)</span>
                <cfelse>
                  <span class="badge bg-secondary ms-1">Imported</span>
                </cfif>
              <cfelse>
                <span class="badge bg-danger">Missing</span>
              </cfif>
            </td>
            <td>
              <cfif NOT Len(cert_friendly_name)>
                <span class="badge bg-danger">No Cert</span>
              <cfelseif cert_type IS "Imported">
                <span class="badge bg-success">Imported</span>
              <cfelseif san_total EQ 0>
                <span class="badge bg-warning text-dark">No SANs</span>
              <cfelseif san_checked EQ 0>
                <span class="badge bg-secondary">Pending</span>
              <cfelseif san_dns_verified EQ san_total>
                <span class="badge bg-success">Verified</span>
                <br><small class="text-muted">#san_dns_verified#/#san_total# SANs</small>
              <cfelseif san_dns_verified GT 0>
                <span class="badge bg-warning text-dark">Partial</span>
                <br><small class="text-muted">#san_dns_verified#/#san_total# SANs</small>
              <cfelseif san_ip_verified GT 0>
                <span class="badge bg-warning text-dark">Awaiting Cert</span>
                <br><small class="text-muted">IP #san_ip_verified#/#san_total#</small>
              <cfelse>
                <span class="badge bg-danger">DNS Failed</span>
                <br><small class="text-muted">0/#san_total# SANs</small>
              </cfif>
            </td>
            <td><cfif IsNumeric(default_quota_mb) AND default_quota_mb GT 0><cfset quotaGb = default_quota_mb / 1024><cfif quotaGb EQ Int(quotaGb)>#Int(quotaGb)#<cfelse>#NumberFormat(quotaGb, "0.0")#</cfif> GB<cfelse><span class="text-muted">Not set</span></cfif></td>
            <td>
              <cfif Len(catchall_mailbox)>
                #encodeForHTML(catchall_mailbox)#
              <cfelse>
                <span class="text-muted">&mdash;</span>
              </cfif>
            </td>
            <td>
              <cfif nextcloud_enabled is 1>
                <span class="badge bg-success">Enabled</span>
              <cfelse>
                <span class="badge bg-secondary">Disabled</span>
              </cfif>
            </td>
            <td>
              <cfif enforce_mfa is 1>
                <span class="badge bg-success">Required</span>
              <cfelse>
                <span class="badge bg-secondary">Optional</span>
              </cfif>
            </td>
            <td>
              <cfif dkim_active GT 0>
                <span class="badge bg-success">Active</span>
              <cfelseif dkim_total GT 0>
                <span class="badge bg-warning">Disabled</span>
              <cfelse>
                <span class="badge bg-secondary">None</span>
              </cfif>
            </td>
            <td>
              <button type="button" class="btn btn-sm btn-primary" title="Edit"
                onclick="openEditModal(#domain_id#);">
                <i class="fas fa-edit"></i>
              </button>
              <button type="button" class="btn btn-sm btn-info" title="DNS Records"
                onclick="openDnsModal('#encodeForJavaScript(domain)#');">
                <i class="fas fa-globe"></i>
              </button>
              <a href="edit_domain_dkim.cfm?id=#domain_id#" class="btn btn-sm btn-secondary" title="DKIM Keys">
                <i class="fas fa-lock"></i>
              </a>
              <cfif domain_type NEQ "hybrid">
              <button type="button" class="btn btn-sm btn-danger" title="Delete"
                onclick="openDeleteModal(#domain_id#, '#encodeForJavaScript(domain)#');">
                <i class="fas fa-trash-alt"></i>
              </button>
              </cfif>
            </td>
          </tr>
        </cfoutput>
      </tbody>
    </table>

  </div>
</div>

      </div>
    </div>
  </main>

  <cfinclude template="./inc/main_footer.cfm" />

</div>

<!-- EDIT MAILBOX DOMAIN MODAL -->
<div class="modal fade" id="editModal" tabindex="-1" aria-hidden="true">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <form method="post" autocomplete="off" id="editMailboxDomainForm">
        <input type="hidden" name="action" value="edit_mailbox_domain">
        <input type="hidden" name="domain_id" id="edit_domain_id" value="">
        <div class="modal-header">
          <h5 class="modal-title">Edit Mailbox Domain</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <div id="editLoading" class="text-center py-4">
            <i class="fas fa-spinner fa-spin fa-2x"></i>
            <p class="mt-2">Loading domain settings...</p>
          </div>
          <div id="editFields" style="display:none;">

            <div class="mb-3">
              <label class="form-label"><strong>Domain Name</strong></label>
              <input type="text" class="form-control" id="edit_domain_name" readonly disabled>
              <small class="text-muted">Domain name cannot be changed after creation.</small>
            </div>

            <label class="form-label"><strong>SAN Certificate</strong></label>
            <div class="card mb-2 border-success">
              <div class="card-body py-2">
                <div class="form-check">
                  <input class="form-check-input" type="radio" name="cert_mode" value="auto"
                         id="edit_cert_mode_auto">
                  <label class="form-check-label w-100" for="edit_cert_mode_auto">
                    <strong>Auto-managed (Let's Encrypt)</strong>
                  </label>
                </div>
              </div>
            </div>

            <div class="card mb-3">
              <div class="card-body py-2">
                <div class="form-check">
                  <input class="form-check-input" type="radio" name="cert_mode" value="existing"
                         id="edit_cert_mode_existing">
                  <label class="form-check-label w-100" for="edit_cert_mode_existing">
                    <strong>Use existing certificate</strong>
                  </label>
                  <div class="ms-4 mt-2">
                    <select class="form-select" name="cert_id" id="edit_cert_id">
                      <option value="">-- Select certificate --</option>
                      <cfoutput query="getCerts">
                      <cfif ListFind(systemCertIds, id) GT 0>
                        <option value="#id#">#encodeForHTMLAttribute(friendly_name)# &mdash; TEMPORARY PLACEHOLDER (replace before production)</option>
                      <cfelse>
                        <option value="#id#">#encodeForHTMLAttribute(friendly_name)# (#type#<cfif Len(domain_name)> - #encodeForHTMLAttribute(domain_name)#</cfif>)</option>
                      </cfif>
                      </cfoutput>
                    </select>
                    <small class="text-muted">
                      For production, use a SAN cert covering <code>autoconfig.&lt;domain&gt;</code>
                      and <code>autodiscover.&lt;domain&gt;</code>. The System Bootstrap Certificate
                      is a placeholder only &mdash; mail clients can't connect until it's replaced.
                    </small>
                  </div>
                </div>
              </div>
            </div>

            <hr>

            <div class="row">
              <div class="col-md-6">
                <div class="mb-3">
                  <label class="form-label"><strong>Default Mailbox Quota (GB)</strong></label>
                  <input type="number" class="form-control" name="default_quota_gb" id="edit_default_quota_gb" min="0.5" max="1024" step="0.5" required>
                </div>
              </div>
              <div class="col-md-6" id="edit_catchall_wrap">
                <div class="mb-3">
                  <label class="form-label"><strong>Catch-All Mailbox</strong></label>
                  <input type="text" class="form-control" name="catchall_mailbox" id="edit_catchall_mailbox" placeholder="postmaster@example.com">
                </div>
              </div>
            </div>

            <div class="form-check form-switch mb-1">
              <input class="form-check-input" type="checkbox" name="nextcloud_enabled" id="edit_nextcloud_enabled" value="1">
              <label class="form-check-label" for="edit_nextcloud_enabled">
                <strong>Enable Nextcloud webmail for this domain</strong>
              </label>
            </div>
            <p class="form-text text-muted mb-3 ms-4 ps-1"><i class="fas fa-info-circle me-1"></i> Default for <strong>new</strong> mailboxes added to this domain. Toggling this does <strong>not</strong> change Nextcloud access for existing mailboxes &mdash; use the per-mailbox <em>Edit Options</em> dialog to adjust an individual user.</p>

            <div class="form-check form-switch mb-1">
              <input class="form-check-input" type="checkbox" name="enforce_mfa" id="edit_enforce_mfa" value="1">
              <label class="form-check-label" for="edit_enforce_mfa">
                <strong>Require Two-Factor Authentication for this domain</strong>
              </label>
            </div>
            <p class="form-text text-muted mb-0 ms-4 ps-1"><i class="fas fa-info-circle me-1"></i> Default for <strong>new</strong> mailboxes added to this domain. Toggling this does <strong>not</strong> change 2FA enforcement for existing mailboxes &mdash; use the per-mailbox <em>Edit Options</em> dialog to adjust an individual user.</p>

            <!--- ============================================================
                 Organization Information (#226)
                 Per-domain metadata used by Pro signature placeholder
                 substitution: {{org.name}}, {{org.phone}}, {{org.address}},
                 {{org.website}}. Pro-only feature; inputs are
                 disabled in Community with an upsell badge.
                 ============================================================ --->
            <hr>

            <h6 class="mb-2">
              <i class="fas fa-building me-1"></i>Organization Information
              <cfif isPro>
                <span class="badge bg-success ms-2">PRO</span>
              <cfelse>
                <span class="badge bg-warning text-dark ms-2"><i class="fas fa-lock"></i> PRO</span>
              </cfif>
            </h6>
            <cfif isPro>
              <p class="form-text text-muted mb-3"><i class="fas fa-info-circle me-1"></i> Used by signature placeholders <code>{{org.name}}</code>, <code>{{org.phone}}</code>, <code>{{org.address}}</code> and <code>{{org.website}}</code>. All fields optional.</p>
            <cfelse>
              <div class="alert alert-warning py-2 mb-3 small">
                <i class="fas fa-star text-warning me-1"></i>
                <strong>Available in Pro Edition.</strong>
                Organization information is used for signature placeholder substitution and LDAP auto-generated signatures.
                <a href="https://www.hermesseg.io" target="_blank">Learn More &rarr;</a>
              </div>
            </cfif>

            <div class="row">
              <div class="col-md-6 mb-3">
                <label class="form-label"><strong>Organization Name</strong></label>
                <input type="text" class="form-control" name="org_name" id="edit_org_name" maxlength="255" placeholder="e.g. Acme Inc." <cfif NOT isPro>disabled</cfif>>
              </div>
              <div class="col-md-6 mb-3">
                <label class="form-label"><strong>Organization Phone</strong></label>
                <input type="text" class="form-control" name="org_phone" id="edit_org_phone" maxlength="64" placeholder="e.g. +1 555 555 0100" <cfif NOT isPro>disabled</cfif>>
              </div>
            </div>

            <div class="mb-3">
              <label class="form-label"><strong>Organization Address</strong></label>
              <textarea class="form-control" name="org_address" id="edit_org_address" rows="3" placeholder="123 Main Street&#10;Suite 400&#10;Anytown, CA 90210" <cfif NOT isPro>disabled</cfif>></textarea>
            </div>

            <div class="mb-3">
              <label class="form-label"><strong>Organization Website</strong></label>
              <input type="text" class="form-control" name="org_website" id="edit_org_website" maxlength="255" placeholder="https://www.example.com" <cfif NOT isPro>disabled</cfif>>
            </div>

            <!--- org_logo_path UI deferred to a follow-up integrating with
                 #230 image pipeline. Column exists so we can populate
                 it later without another migration. --->

            <hr>

            <div class="form-check form-switch mb-1">
              <input class="form-check-input" type="checkbox" name="allow_user_signatures" id="edit_allow_user_signatures" value="1">
              <label class="form-check-label" for="edit_allow_user_signatures">
                <strong>Allow users in this domain to manage their own signatures</strong>
              </label>
            </div>
            <p class="form-text text-muted mb-0 ms-4 ps-1"><i class="fas fa-info-circle me-1"></i> When on, users see a Signature page in <code>/users/2/</code>. When off, the page is hidden and any user-edited signature rows for this domain are ignored at send time.</p>

          </div>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary">Save Changes</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!-- DELETE CONFIRMATION MODAL -->
<div class="modal fade" id="deleteModal" tabindex="-1" aria-hidden="true">
  <div class="modal-dialog">
    <div class="modal-content">
      <form method="post">
        <input type="hidden" name="action" value="delete_mailbox_domain">
        <input type="hidden" name="domain_id" id="delete_domain_id" value="">
        <div class="modal-header bg-danger text-white">
          <h5 class="modal-title">Delete Mailbox Domain</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>Are you sure you want to delete <strong id="delete_domain_name"></strong>?</p>
          <p>This will remove:</p>
          <ul>
            <li>The domain's Postfix transport, sender, and recipient rules</li>
            <li>All SAN subdomains (<code>mail.</code>, <code>autodiscover.</code>, <code>autoconfig.</code>, <code>imap.</code>, <code>pop.</code>, <code>smtp.</code>)</li>
            <li>The mailbox domain record</li>
          </ul>
          <div class="alert alert-warning py-2 mb-2">
            <i class="fas fa-exclamation-triangle"></i>
            <strong>Mailbox data on disk is NOT deleted.</strong> Remove mailbox directories manually if needed.
          </div>
          <div class="alert alert-info py-2 mb-0 small">
            <i class="fas fa-info-circle"></i>
            If the bound certificate has no other domains, you will be prompted to delete it as well.
            Note: Let's Encrypt limits duplicate certificates to 5 per week &mdash; avoid deleting and
            re-requesting the same cert repeatedly.
          </div>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-danger">Delete</button>
        </div>
      </form>
    </div>
  </div>
</div>

<script>
$(document).ready(function() {
  $('#mailboxDomainsTable').DataTable({
    dom: 'Blfrtip',
    buttons: ['copy', 'csv', 'excel', 'pdf', 'print'],
    stateSave: true,
    lengthMenu: [[25, 50, 100, -1], ['25 rows', '50 rows', '100 rows', 'Show all']],
    order: [[0, 'asc']],
    columnDefs: [
      { orderable: false, targets: [8] },
      { searchable: false, targets: [7] }
    ]
  });

  // Add form: cert mode toggle enables/disables cert select
  $('input[name="cert_mode"]').on('change', function() {
    var modalContext = $(this).closest('.modal').attr('id');
    var prefix = (modalContext === 'addModal') ? 'add_' : 'edit_';
    if ($(this).val() === 'existing') {
      $('#' + prefix + 'cert_id').prop('disabled', false);
    } else {
      $('#' + prefix + 'cert_id').prop('disabled', true).val('');
    }
  });
});

function openEditModal(mailboxDomainId) {
  document.getElementById('edit_domain_id').value = mailboxDomainId;
  document.getElementById('editLoading').style.display = '';
  document.getElementById('editFields').style.display = 'none';

  var modal = new bootstrap.Modal(document.getElementById('editModal'));
  modal.show();

  $.ajax({
    url: './inc/get_mailbox_domain_json.cfm',
    type: 'POST',
    data: { id: mailboxDomainId },
    dataType: 'json',
    success: function(data) {
      if (data.error) {
        alert('Error: ' + data.error);
        return;
      }
      document.getElementById('edit_domain_name').value = data.domain;
      // A converted (hybrid) domain may have no default quota yet: offer 5 GB, as the Add form does.
      document.getElementById('edit_default_quota_gb').value = (data.default_quota_mb > 0) ? (data.default_quota_mb / 1024).toFixed(2).replace(/\.?0+$/, '') : '5';
      document.getElementById('edit_catchall_mailbox').value = data.catchall_mailbox || '';
      // No catch-all on a hybrid domain: it would capture the relayed users' mail too.
      document.getElementById('edit_catchall_wrap').style.display = (data.type === 'hybrid') ? 'none' : '';
      document.getElementById('edit_nextcloud_enabled').checked = (data.nextcloud_enabled == 1);
      document.getElementById('edit_enforce_mfa').checked = (data.enforce_mfa == 1);
      // #226 org info + per-domain user-portal signature toggle
      document.getElementById('edit_org_name').value = data.org_name || '';
      document.getElementById('edit_org_phone').value = data.org_phone || '';
      document.getElementById('edit_org_address').value = data.org_address || '';
      document.getElementById('edit_org_website').value = data.org_website || '';
      document.getElementById('edit_allow_user_signatures').checked = (data.allow_user_signatures == 1);

      // Determine cert mode
      if (data.cert_type === 'Acme') {
        document.getElementById('edit_cert_mode_auto').checked = true;
        document.getElementById('edit_cert_id').value = '';
        document.getElementById('edit_cert_id').disabled = true;
      } else {
        document.getElementById('edit_cert_mode_existing').checked = true;
        document.getElementById('edit_cert_id').value = data.cert_id || '';
        document.getElementById('edit_cert_id').disabled = false;
      }

      document.getElementById('editLoading').style.display = 'none';
      document.getElementById('editFields').style.display = '';
    },
    error: function(xhr, status, error) {
      document.getElementById('editLoading').innerHTML =
        '<div class="alert alert-danger">Failed to load domain: ' + error + '</div>';
    }
  });
}

function openDeleteModal(mailboxDomainId, domainName) {
  document.getElementById('delete_domain_id').value = mailboxDomainId;
  document.getElementById('delete_domain_name').textContent = domainName;
  var modal = new bootstrap.Modal(document.getElementById('deleteModal'));
  modal.show();
}

function openDnsModal(domain) {
  var host = '<cfoutput>#encodeForJavaScript(consoleHost)#</cfoutput>';
  document.getElementById('dns_domain_title').textContent = domain;

  var records = [
    { section: 'Email Routing', records: [
      { type: 'MX', name: domain, value: '10 ' + host + '.', purpose: 'Mail routing' }
    ]},
    { section: 'Email Client Auto-Configuration', records: [
      { type: 'CNAME', name: 'autoconfig.' + domain, value: host + '.', purpose: 'Mozilla Thunderbird / K-9 Mail' },
      { type: 'CNAME', name: 'autodiscover.' + domain, value: host + '.', purpose: 'Microsoft Outlook / iOS Mail' },
      { type: 'SRV', name: '_autodiscover._tcp.' + domain, value: '0 0 443 ' + host + '.', purpose: 'Autodiscover SRV (Thunderbird CalDAV/CardDAV chain)' }
    ]},
    { section: 'Email Service Discovery (SRV)', records: [
      { type: 'SRV', name: '_imap._tcp.' + domain, value: '0 0 143 ' + host + '.', purpose: 'IMAP STARTTLS' },
      { type: 'SRV', name: '_imaps._tcp.' + domain, value: '0 0 993 ' + host + '.', purpose: 'IMAP SSL' },
      { type: 'SRV', name: '_pop3._tcp.' + domain, value: '0 0 110 ' + host + '.', purpose: 'POP3 STARTTLS' },
      { type: 'SRV', name: '_pop3s._tcp.' + domain, value: '0 0 995 ' + host + '.', purpose: 'POP3 SSL' },
      { type: 'SRV', name: '_submission._tcp.' + domain, value: '0 0 587 ' + host + '.', purpose: 'SMTP submission (STARTTLS)' },
      { type: 'SRV', name: '_submissions._tcp.' + domain, value: '0 0 465 ' + host + '.', purpose: 'SMTP submission (implicit TLS)' },
      { type: 'SRV', name: '_sieve._tcp.' + domain, value: '0 0 4190 ' + host + '.', purpose: 'ManageSieve' }
    ]},
    { section: 'CalDAV / CardDAV Auto-Discovery (Required for calendar and contacts auto-setup)', records: [
      { type: 'SRV', name: '_caldavs._tcp.' + domain, value: '0 0 443 ' + host + '.', purpose: 'Calendar server discovery' },
      { type: 'TXT', name: '_caldavs._tcp.' + domain, value: 'path=/nc/remote.php/dav/', purpose: 'Calendar DAV path' },
      { type: 'SRV', name: '_carddavs._tcp.' + domain, value: '0 0 443 ' + host + '.', purpose: 'Contacts server discovery' },
      { type: 'TXT', name: '_carddavs._tcp.' + domain, value: 'path=/nc/remote.php/dav/', purpose: 'Contacts DAV path' }
    ]},
    { section: 'Email Security', records: [
      { type: 'TXT', name: domain, value: 'v=spf1 mx a:' + host + ' ~all', purpose: 'SPF (example)' },
      { type: 'TXT', name: '_dmarc.' + domain, value: 'v=DMARC1; p=quarantine; rua=mailto:postmaster@' + domain, purpose: 'DMARC (example)' }
    ]}
  ];

  var tbody = document.getElementById('dns_records_body');
  tbody.innerHTML = '';
  records.forEach(function(section) {
    var headerTr = document.createElement('tr');
    headerTr.innerHTML = '<td colspan="4" class="bg-light fw-bold small text-uppercase py-1">' + section.section + '</td>';
    tbody.appendChild(headerTr);
    section.records.forEach(function(r) {
      var tr = document.createElement('tr');
      tr.innerHTML =
        '<td><span class="badge bg-secondary">' + r.type + '</span></td>' +
        '<td><code>' + r.name + '</code></td>' +
        '<td><code>' + r.value + '</code></td>' +
        '<td class="text-muted small">' + r.purpose + '</td>';
      tbody.appendChild(tr);
    });
  });

  var modal = new bootstrap.Modal(document.getElementById('dnsModal'));
  modal.show();
}
</script>

<!-- DNS RECORDS MODAL -->
<div class="modal fade" id="dnsModal" tabindex="-1" aria-hidden="true">
  <div class="modal-dialog modal-xl">
    <div class="modal-content">
      <div class="modal-header bg-info text-white">
        <h5 class="modal-title"><i class="fas fa-globe"></i> DNS Records for <span id="dns_domain_title"></span></h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
      </div>
      <div class="modal-body">
        <p>Configure the following DNS records at your domain registrar or DNS provider. DKIM TXT records are managed separately on the <strong>DKIM Keys</strong> page.</p>
        <div class="table-responsive">
          <table class="table table-sm table-bordered">
            <thead class="table-light">
              <tr>
                <th style="width:70px">Type</th>
                <th>Name</th>
                <th>Value</th>
                <th style="width:180px">Purpose</th>
              </tr>
            </thead>
            <tbody id="dns_records_body">
            </tbody>
          </table>
        </div>
        <div class="alert alert-info py-2 mb-2 small">
          <i class="fas fa-info-circle"></i>
          <strong>SPF and DMARC</strong> records shown are examples. Adjust the SPF mechanisms and DMARC policy to match your environment. DKIM TXT records are generated automatically when you create DKIM keys for this domain.
        </div>
        <div class="alert alert-secondary py-2 mb-0 small">
          <i class="fas fa-info-circle"></i>
          <strong>Optional CNAME records:</strong> If you have additional SANs configured (e.g., <code>mail</code>, <code>imap</code>, <code>smtp</code>, <code>pop</code>), create CNAME records pointing each prefix to <code><cfoutput>#consoleHost#</cfoutput></code>. For example: <code>mail.domain.com CNAME <cfoutput>#consoleHost#</cfoutput>.</code>
        </div>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Close</button>
      </div>
    </div>
  </div>
</div>

</body>
</html>
