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
  <title>Hermes SEG | System Logs</title>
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
            <h1 class="m-0">System Logs</h1>
          </div>
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="#">Home</a></li>
              <li class="breadcrumb-item active">System Logs</li>
            </ol>
          </div>
        </div>
      </div>
    </div>

    <div class="app-content">
      <div class="container-fluid">

<cfparam name="m" default="0">
<!--- Actions come from a POSTed form only. cfparam alone would pick up
     ?action= from the URL, so a link or image could run an action. --->
<cfset action = "">

<cfif StructKeyExists(session, "m") AND session.m is not "">
  <cfset m = session.m>
</cfif>
<cfif StructKeyExists(form, "action") AND form.action is not "">
  <cfset action = form.action>
</cfif>

<!--- ACTIONS: Remote Syslog (#435, Pro; the include checks the edition and ends with cflocation) --->
<cfif action is "save_forward" OR action is "test_forward">
  <cfinclude template="inc/syslog_forward_action.cfm">
</cfif>

<!--- ACTIONS: Detailed message processing logging (#333; the include ends with cflocation) --->
<cfif action is "detailed_logging_on" OR action is "detailed_logging_off">
  <cfinclude template="inc/detailed_logging_action.cfm">
</cfif>

<!--- ACTION: Set Log Retention --->
<cfif action is "save_retention">
  <!--- Only the periods the list offers --->
  <cfif StructKeyExists(form, "logretention") AND ListFind("7,15,30,60,90,120,180", Trim(form.logretention))>
    <cfquery datasource="hermes">
      UPDATE parameters2 SET value2 = <cfqueryparam value="#form.logretention#" cfsqltype="cf_sql_integer">
      WHERE parameter = 'system_log_retention' AND module = 'systemlog'
    </cfquery>
    <cfset session.m = 1>
  <cfelse>
    <cfset session.m = 2>
  </cfif>
  <cflocation url="view_system_logs.cfm" addtoken="no">
</cfif>

<!--- Default date range: last 24 hours --->
<cfset defaultenddate = DateFormat(Now(), "yyyy-mm-dd") & " 23:59:59">
<cfset defaultstartdate = DateFormat(DateAdd("h", -24, Now()), "yyyy-mm-dd") & " 00:00:00">

<!--- Read URL parameters with validation --->
<cfparam name="url.startdate" default="#defaultstartdate#">
<cfparam name="url.enddate" default="#defaultenddate#">
<cfparam name="url.limit" default="1000">
<cfparam name="url.facility" default="">
<cfparam name="url.q" default="">

<cfset startdate = url.startdate>
<cfset enddate = url.enddate>
<cfset limit = url.limit>
<!--- facility can be a comma-delimited list from multi-select. Each must look
     like a syslog tag; anything else is dropped. --->
<cfset facilityList = "">
<cfloop list="#url.facility#" index="fac">
  <!--- a trailing colon (tag as stored, e.g. "authelia:") is dropped --->
  <cfset fac = REReplace(Trim(fac), ":$", "")>
  <cfif REFind("^[A-Za-z0-9_./ -]{1,60}$", fac)>
    <cfset facilityList = ListAppend(facilityList, fac)>
  </cfif>
</cfloop>

<!--- Search text. It only reaches a parameterised LIKE and HTML-encoded output,
     so any printable text is allowed, including < > (from=<user@domain.tld>).
     Control characters and very long values are refused. --->
<cfset searchText = Trim(url.q)>
<cfset searchError = "">
<cfif Len(searchText) GT 200 OR REFind("[\x00-\x1F\x7F]", searchText)>
  <cfset searchError = "The search text can be at most 200 characters, without line breaks or tabs. It was not used.">
  <cfset searchText = "">
</cfif>
<!--- LIKE wildcards in the text are matched literally --->
<cfset searchLike = "%" & Replace(Replace(Replace(searchText, "\", "\\", "ALL"), "%", "\%", "ALL"), "_", "\_", "ALL") & "%">

<!--- Validate dates --->
<cfif NOT isValid("date", startdate)><cfset startdate = defaultstartdate></cfif>
<cfif NOT isValid("date", enddate)><cfset enddate = defaultenddate></cfif>
<cfif DateCompare(ParseDateTime(startdate), ParseDateTime(enddate)) GT 0>
  <cfset swapdate = startdate><cfset startdate = enddate><cfset enddate = swapdate>
</cfif>

<!--- Validate limit --->
<cfset validLimits = "1000,1500,2500,5000,10000,15000">
<cfif NOT ListFindNoCase(validLimits, limit)><cfset limit = 1000></cfif>

<!--- Get distinct facilities for filter dropdown --->
<cfquery name="getFacilities" datasource="syslog">
  <!--- "postfix/smtpd[123]:" and "nginx-access:" both become the bare name --->
  SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(SysLogTag, '[', 1), ':', 1) AS facility
  FROM SystemEvents
  WHERE ReceivedAt BETWEEN <cfqueryparam value="#startdate#" cfsqltype="cf_sql_timestamp">
    AND <cfqueryparam value="#enddate#" cfsqltype="cf_sql_timestamp">
  ORDER BY facility ASC
</cfquery>

<!--- Get logs with optional facility filter (supports multiple facilities) --->
<cfquery name="getlogs" datasource="syslog">
  SELECT ReceivedAt, Message, SysLogTag FROM SystemEvents
  WHERE ReceivedAt BETWEEN <cfqueryparam value="#startdate#" cfsqltype="cf_sql_timestamp">
    AND <cfqueryparam value="#enddate#" cfsqltype="cf_sql_timestamp">
  <cfif facilityList is not "">
    AND (
      <cfset i = 0>
      <cfloop list="#facilityList#" index="fac">
        <cfset i = i + 1>
        <cfif i GT 1> OR </cfif>
        <!--- name[pid]: or name: so "nginx" does not also match "nginx-access" --->
        (SysLogTag LIKE <cfqueryparam value="#Replace(Replace(trim(fac), '_', '\_', 'ALL'), '%', '\%', 'ALL')#[%" cfsqltype="cf_sql_varchar">
         OR SysLogTag LIKE <cfqueryparam value="#Replace(Replace(trim(fac), '_', '\_', 'ALL'), '%', '\%', 'ALL')#:%" cfsqltype="cf_sql_varchar">
         OR SysLogTag = <cfqueryparam value="#trim(fac)#" cfsqltype="cf_sql_varchar">)
      </cfloop>
    )
  </cfif>
  <cfif searchText is not "">
    AND Message LIKE <cfqueryparam value="#searchLike#" cfsqltype="cf_sql_varchar">
  </cfif>
  ORDER BY ReceivedAt DESC
  LIMIT <cfqueryparam value="#limit#" cfsqltype="cf_sql_integer">
</cfquery>

<!--- Get log retention setting --->
<cfquery name="getlogretention" datasource="hermes">
  SELECT value2 FROM parameters2 WHERE parameter = 'system_log_retention' AND module = 'systemlog'
</cfquery>
<cfset logretention = getlogretention.value2>

<cfset session.m = "">

<!--- ALERTS --->
<cfif m is "1">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Log retention saved successfully.
  </div>
</cfif>
<cfif m is "2">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Choose one of the retention periods in the list.
  </div>
</cfif>

<!-- LOG RETENTION CARD -->
<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-cog"></i> Log Retention</h3>
  </div>
  <div class="card-body">
    <form method="post" autocomplete="off">
      <input type="hidden" name="action" value="save_retention">
      <div class="row">
        <div class="col-md-3">
          <div class="mb-3">
            <label class="form-label"><strong>Retention Period</strong></label>
            <select class="form-select" name="logretention">
              <cfloop list="7,15,30,60,90,120,180" index="d">
                <cfoutput><option value="#d#" <cfif logretention is d>selected</cfif>>#d# Days</option></cfoutput>
              </cfloop>
            </select>
          </div>
        </div>
        <div class="col-md-3 d-flex align-items-end pb-4">
          <button type="submit" class="btn btn-primary"
            onclick="this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Saving...';this.form.submit();">
            <i class="fas fa-save"></i> Save
          </button>
        </div>
      </div>
    </form>
  </div>
</div>

<!-- DETAILED MESSAGE PROCESSING LOGGING (#333) -->
<cfinclude template="inc/detailed_logging_card.cfm">

<!-- REMOTE SYSLOG (#435) -->
<cfinclude template="inc/syslog_forward_card.cfm">

<!-- LOGS NOT SHOWN HERE -->
<div class="card card-outline card-secondary mb-4">
  <div class="card-header">
    <h3 class="card-title">
      <button type="button" class="btn btn-sm btn-outline-secondary me-2" id="toggleLogsNotShown" title="Expand">
        <i class="fas fa-chevron-down"></i>
      </button>
      <i class="fas fa-circle-info"></i> Logs Not Shown Here
    </h3>
  </div>
  <div class="collapse" id="logsNotShown">
   <div class="card-body">

    <p>
      Every Hermes service logs to the database below. A few kinds of line are
      left out on purpose, because they are many and rarely needed. Tokens in
      web addresses (login, reset and share links) are stored masked, with only
      the last 4 characters. To read what is left out, run the command on the
      Hermes host over SSH:
    </p>

    <div class="table-responsive">
      <table class="table table-sm table-striped align-middle">
        <thead>
          <tr>
            <th>Not stored</th>
            <th>How to read it</th>
          </tr>
        </thead>
        <tbody>
            <tr>
              <td>Dovecot debug log</td>
              <td><code class="user-select-all">docker exec hermes_dovecot tail -n 200 /logs/dovecot-debug.log</code></td>
            </tr>
            <tr>
              <td>Authelia debug and trace lines (successful logins are kept)</td>
              <td><code class="user-select-all">docker exec hermes_authelia tail -n 200 /logs/authelia.log</code></td>
            </tr>
            <tr>
              <td>Nginx requests for images, scripts and stylesheets, and unmasked addresses</td>
              <td><code class="user-select-all">docker exec hermes_nginx tail -n 200 /var/log/nginx/hermes_access.log</code></td>
            </tr>
            <tr>
              <td>Lucee application logs</td>
              <td><code class="user-select-all">docker exec hermes_commandbox ls /serverhome/WEB-INF/lucee-server/context/logs</code></td>
            </tr>
        </tbody>
      </table>
    </div>

    <p class="mb-1">
      Lines written before the upgrade to v261214 were not imported. They are
      still in the log files, which are rotated nightly and compressed, keeping
      as many days as the retention period above. <code>zgrep</code> searches
      the compressed ones:
    </p>
    <p class="mb-0">
      <code class="user-select-all">docker exec hermes_dovecot sh -c "zgrep PATTERN /logs/*.gz"</code>
    </p>

   </div>
  </div>
</div>

<!-- LOG VIEWER CARD -->
<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-file-alt"></i> System Logs</h3>
  </div>
  <div class="card-body">

    <!-- FILTER FORM -->
    <form method="get" autocomplete="off" class="mb-4">
      <div class="row">
        <div class="col-md-3">
          <div class="mb-3">
            <label class="form-label"><strong>Start Date/Time</strong></label>
            <div class="input-group" id="startdatetime" data-td-target-input="nearest" data-td-target-toggle="nearest">
              <cfoutput>
              <input type="text" name="startdate" value="#EncodeForHTMLAttribute(startdate)#" class="form-control" data-td-target="##startdatetime"/>
              </cfoutput>
              <span class="input-group-text" data-td-target="#startdatetime" data-td-toggle="datetimepicker">
                <i class="fa fa-calendar"></i>
              </span>
            </div>
          </div>
        </div>
        <div class="col-md-3">
          <div class="mb-3">
            <label class="form-label"><strong>End Date/Time</strong></label>
            <div class="input-group" id="enddatetime" data-td-target-input="nearest" data-td-target-toggle="nearest">
              <cfoutput>
              <input type="text" name="enddate" value="#EncodeForHTMLAttribute(enddate)#" class="form-control" data-td-target="##enddatetime"/>
              </cfoutput>
              <span class="input-group-text" data-td-target="#enddatetime" data-td-toggle="datetimepicker">
                <i class="fa fa-calendar"></i>
              </span>
            </div>
          </div>
        </div>
        <div class="col-md-3">
          <div class="mb-3">
            <label class="form-label"><strong>Facility</strong>
              <a href="#facilityGuide" class="small fw-normal ms-2" data-bs-toggle="collapse" role="button"
                aria-expanded="false" aria-controls="facilityGuide">Which service is which?</a>
            </label>
            <select id="facilitySelect" class="form-select" name="facility" multiple placeholder="All Facilities">
              <cfoutput query="getFacilities">
                <cfif getFacilities.facility is not "">
                  <option value="#encodeForHTMLAttribute(getFacilities.facility)#" <cfif ListFindNoCase(facilityList, getFacilities.facility)>selected</cfif>>#encodeForHTML(getFacilities.facility)#</option>
                </cfif>
              </cfoutput>
            </select>
          </div>
        </div>
        <div class="col-md-1">
          <div class="mb-3">
            <label class="form-label"><strong>Limit</strong></label>
            <select class="form-select" name="limit">
              <cfloop list="1000,1500,2500,5000,10000,15000" index="l">
                <cfoutput><option value="#l#" <cfif limit is l>selected</cfif>>#l#</option></cfoutput>
              </cfloop>
            </select>
          </div>
        </div>
        <div class="col-md-2 d-flex align-items-end pb-4">
          <button type="submit" class="btn btn-primary"
            onclick="this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Fetching...';this.form.submit();">
            <i class="fas fa-search"></i> Fetch Logs
          </button>
        </div>
      </div>
      <div class="row">
        <div class="col-md-9">
          <div class="mb-3">
            <label class="form-label" for="logSearch"><strong>Search</strong></label>
            <cfoutput>
            <input type="text" id="logSearch" name="q" value="#encodeForHTMLAttribute(searchText)#" class="form-control" maxlength="200"
              placeholder="Text in the message, e.g. an address, a queue ID or an IP">
            </cfoutput>
            <div class="form-text">Searches all messages in the date range on the server, not only the rows shown. Not case-sensitive. Leave empty to list everything.</div>
          </div>
        </div>
      </div>
      <div class="collapse" id="facilityGuide">
        <div class="row small border rounded bg-body-secondary mx-0 mb-3 py-2 gy-1">
          <div class="col-md-4 col-sm-6"><code>postfix/*</code> Postfix: SMTP in and out, queue, delivery</div>
          <div class="col-md-4 col-sm-6"><code>opendkim</code> DKIM signing and checks</div>
          <div class="col-md-4 col-sm-6"><code>amavis</code> Content filter: spam and virus verdicts</div>
          <div class="col-md-4 col-sm-6"><code>opendmarc</code> DMARC verdicts</div>
          <div class="col-md-4 col-sm-6"><code>openarc</code> ARC sealing and checks</div>
          <div class="col-md-4 col-sm-6"><code>clamav</code> Antivirus: signature loads, errors</div>
          <div class="col-md-4 col-sm-6"><code>slapd</code> LDAP directory: logins, lookups</div>
          <div class="col-md-4 col-sm-6"><code>authelia</code> Console logins, MFA, lockouts</div>
          <div class="col-md-4 col-sm-6"><code>dovecot</code> IMAP, POP, mailbox delivery, quota</div>
          <div class="col-md-4 col-sm-6"><code>nginx-access</code> Web requests: console, portal, webmail, Nextcloud</div>
          <div class="col-md-4 col-sm-6"><code>nginx</code> Web server errors, TLS failures</div>
          <div class="col-md-4 col-sm-6"><code>nextcloud</code> Nextcloud</div>
          <div class="col-md-4 col-sm-6"><code>linkguard</code> Link Guard: link rewriting, clicks</div>
          <div class="col-md-4 col-sm-6"><code>body_milter</code> Disclaimers, banners, signatures</div>
          <div class="col-md-4 col-sm-6"><code>ciphermail</code> S/MIME and PGP encryption</div>
          <div class="col-md-4 col-sm-6"><code>unbound</code> DNS, DNSSEC, DNSBL lookups</div>
          <div class="col-md-4 col-sm-6"><code>mariadb</code> Database</div>
          <div class="col-md-4 col-sm-6"><code>ofelia</code> Scheduled tasks</div>
          <div class="col-md-4 col-sm-6"><code>console</code> Admin console server (Lucee)</div>
          <div class="col-md-4 col-sm-6"><code>fail2ban</code> Intrusion prevention bans</div>
        </div>
      </div>
      <cfif searchError is not "">
        <div class="alert alert-danger"><cfoutput>#encodeForHTML(searchError)#</cfoutput></div>
      </cfif>
      <cfif limit GTE 10000>
        <div class="callout callout-warning mb-0">
          <p class="mb-0"><i class="icon fas fa-exclamation-triangle"></i> High result limits (10000+) will significantly increase page loading time.</p>
        </div>
      </cfif>
    </form>

    <!-- LOGS TABLE -->
    <cfif getlogs.recordcount GTE limit>
      <div class="callout callout-warning">
        <p class="mb-0"><i class="icon fas fa-exclamation-triangle"></i>
          <cfoutput>Showing the newest #limit# matches only; older ones in the date range are not listed.</cfoutput>
          Narrow the date range, choose a facility or add search text to see them.</p>
      </div>
    </cfif>
    <cfif getlogs.recordcount GTE 1>
      <!--- Long lines (Nextcloud JSON, stack traces) wrap anywhere and show
            about 5 lines until clicked. The label is CSS, so the export
            buttons still get the message text only. --->
      <style>
        .log-msg { overflow-wrap: anywhere; word-break: break-word; }
        .log-msg.long { max-height: 7.5em; overflow: hidden; position: relative; cursor: pointer; }
        .log-msg.long::after { content: "Click to show all"; position: absolute; right: 0; bottom: 0; left: 0;
          padding-top: 1.5em; text-align: right; font-size: 0.8em; color: var(--bs-link-color);
          background: linear-gradient(to bottom, transparent, var(--bs-body-bg) 70%); }
        .log-msg.long.open { max-height: none; }
        .log-msg.long.open::after { content: "Click to collapse"; position: static; display: block; padding-top: 0; background: none; }
      </style>
      <table id="logsTable" class="table table-bordered table-hover table-striped" style="width:100%">
        <thead>
          <tr>
            <th>Date/Time</th>
            <th>Message</th>
            <th>Facility</th>
          </tr>
        </thead>
        <tbody>
          <cfoutput query="getlogs">
            <tr>
              <td>#DateFormat(ReceivedAt, "mm/dd/yyyy")# #TimeFormat(ReceivedAt, "HH:mm:ss")#</td>
              <td><div class="log-msg<cfif Len(Message) GT 500> long</cfif>">#encodeForHTML(Message)#</div></td>
              <td><span class="badge bg-secondary">#encodeForHTML(SysLogTag)#</span></td>
            </tr>
          </cfoutput>
        </tbody>
      </table>
    <cfelse>
      <div class="alert alert-info">
        <i class="icon fa fa-info-circle"></i> No logs found for the selected date range and filter.
      </div>
    </cfif>

  </div>
</div>

      </div>
    </div>
  </main>

  <cfinclude template="./inc/main_footer.cfm" />

</div>

<script>
$(document).ready(function() {
    // "Logs Not Shown Here" collapsible (chevron down/up), matching the
    // Troubleshooting Commands card on view_intrusion_prevention.cfm.
    $('#toggleLogsNotShown').on('click', function() { $('#logsNotShown').collapse('toggle'); });
    $('#logsNotShown').on('shown.bs.collapse', function() {
        $('#toggleLogsNotShown').find('i').removeClass('fa-chevron-down').addClass('fa-chevron-up');
        $('#toggleLogsNotShown').attr('title', 'Collapse');
    });
    $('#logsNotShown').on('hidden.bs.collapse', function() {
        $('#toggleLogsNotShown').find('i').removeClass('fa-chevron-up').addClass('fa-chevron-down');
        $('#toggleLogsNotShown').attr('title', 'Expand');
    });

  // Expand/collapse a long message; not when the click ends a text selection
  $('#logsTable').on('click', '.log-msg.long', function() {
    if (window.getSelection && window.getSelection().toString().length) return;
    $(this).toggleClass('open');
  });

  $('#logsTable').DataTable({
    dom: 'Blfrtip',
    buttons: ['copy', 'csv', 'excel', 'pdf', 'print'],
    stateSave: true,
    lengthMenu: [[50, 75, 100, -1], ['50 rows', '75 rows', '100 rows', 'Show all']],
    order: [[0, 'desc']],
    columnDefs: [
      { width: '180px', targets: [0] },
      { width: '120px', targets: [2] }
    ]
  });
});

// Tom Select multi-select for Facility filter
new TomSelect('#facilitySelect', {
  plugins: {
    'remove_button': { title: 'Remove' },
    'clear_button': { title: 'Clear All', html: function(data) { return '<button type="button" class="btn btn-sm btn-outline-secondary ms-1" style="padding:0 6px;font-size:0.75rem;line-height:1.5;">&times; Clear</button>'; } }
  },
  placeholder: 'All Facilities'
});

// Tempus Dominus datetime pickers
document.addEventListener('DOMContentLoaded', function() {
  var pickerOptions = {
    display: {
      sideBySide: true,
      components: { clock: true, seconds: true }
    },
    localization: {
      hourCycle: 'h23',
      format: 'yyyy-MM-dd HH:mm:ss',
      dayViewHeaderFormat: { month: 'long', year: 'numeric' }
    }
  };

  new tempusDominus.TempusDominus(document.getElementById('startdatetime'), pickerOptions);
  new tempusDominus.TempusDominus(document.getElementById('enddatetime'), pickerOptions);
});
</script>

</body>
</html>
