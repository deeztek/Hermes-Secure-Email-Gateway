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
  <title>Hermes SEG | System Notifications</title>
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
            <h1 class="m-0">System Notifications</h1>
          </div>
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="#">Home</a></li>
              <li class="breadcrumb-item active">System Notifications</li>
            </ol>
          </div>
        </div>
      </div>
    </div>

    <div class="app-content">
      <div class="container-fluid">

<cfparam name="m" default="0">
<cfif StructKeyExists(session, "m") AND session.m is not "">
  <cfset m = session.m>
</cfif>

<cfparam name="action" default="">
<cfif StructKeyExists(form, "form_action")>
  <cfset action = form.form_action>
<cfelseif StructKeyExists(form, "action")>
  <cfset action = form.action>
</cfif>

<!--- GET CURRENT PUSHOVER SETTINGS --->
<cfquery name="getPushoverSettings" datasource="hermes">
    SELECT parameter, value FROM system_settings
    WHERE parameter IN ('pushover_enabled', 'pushover_api_token', 'pushover_user_key')
</cfquery>

<cfset pushover_enabled = "0">
<cfset pushover_api_token = "">
<cfset pushover_user_key = "">

<cfloop query="getPushoverSettings">
    <cfif parameter EQ "pushover_enabled">
        <cfset pushover_enabled = value>
    <cfelseif parameter EQ "pushover_api_token">
        <cfset pushover_api_token = value>
    <cfelseif parameter EQ "pushover_user_key">
        <cfset pushover_user_key = value>
    </cfif>
</cfloop>

<!--- TOGGLE NOTIFICATION --->
<cfif action EQ "toggle_notification">

    <cfif NOT StructKeyExists(form, "notification_id") OR NOT isValid("integer", form.notification_id)>
        <cfset session.m = 20>
        <cflocation url="view_system_notifications.cfm" addtoken="no">
    </cfif>

    <!--- Switches only the Pushover copy. The checks always run and always
         e-mail, so no scheduled job is turned on or off here. --->
    <cfquery datasource="hermes">
        UPDATE pushover_notifications SET enabled = CASE WHEN enabled = 1 THEN 2 ELSE 1 END
        WHERE id = <cfqueryparam value="#form.notification_id#" cfsqltype="cf_sql_integer">
    </cfquery>

    <cfset session.m = 9>
    <cflocation url="view_system_notifications.cfm" addtoken="no">
</cfif>

<!--- PROCESS FORM SUBMISSION --->
<cfif action EQ "save_pushover">

    <!--- VALIDATE FORM FIELDS --->
    <cfif NOT StructKeyExists(form, "pushover_enabled")>
        <cfset m = "System Notifications: pushover_enabled does not exist">
        <cfinclude template="./inc/error.cfm">
        <cfabort>
    </cfif>

    <cfif form.pushover_enabled NEQ "0" AND form.pushover_enabled NEQ "1">
        <cfset m = "System Notifications: pushover_enabled is not 0 or 1">
        <cfinclude template="./inc/error.cfm">
        <cfabort>
    </cfif>

    <!--- The form never shows the stored token and key. A blank field keeps
         the stored value; a value typed in replaces it and must be valid. --->
    <cfset newToken = pushover_api_token>
    <cfset newKey = pushover_user_key>
    <cfif StructKeyExists(form, "pushover_api_token") AND Len(Trim(form.pushover_api_token))>
        <cfif NOT REFind("^[a-zA-Z0-9]{30}$", Trim(form.pushover_api_token))>
            <cfset session.m = 4>
            <cflocation url="view_system_notifications.cfm" addtoken="no">
        </cfif>
        <cfset newToken = Trim(form.pushover_api_token)>
    </cfif>
    <cfif StructKeyExists(form, "pushover_user_key") AND Len(Trim(form.pushover_user_key))>
        <cfif NOT REFind("^[a-zA-Z0-9]{30}$", Trim(form.pushover_user_key))>
            <cfset session.m = 5>
            <cflocation url="view_system_notifications.cfm" addtoken="no">
        </cfif>
        <cfset newKey = Trim(form.pushover_user_key)>
    </cfif>

    <!--- Enabling needs both, typed now or stored before --->
    <cfif form.pushover_enabled EQ "1">
        <cfif NOT REFind("^[a-zA-Z0-9]{30}$", newToken)>
            <cfset session.m = 2>
            <cflocation url="view_system_notifications.cfm" addtoken="no">
        </cfif>
        <cfif NOT REFind("^[a-zA-Z0-9]{30}$", newKey)>
            <cfset session.m = 3>
            <cflocation url="view_system_notifications.cfm" addtoken="no">
        </cfif>
    </cfif>

    <!--- UPDATE PUSHOVER SETTINGS --->
    <cfquery datasource="hermes">
        UPDATE system_settings SET value = <cfqueryparam cfsqltype="cf_sql_varchar" value="#form.pushover_enabled#">
        WHERE parameter = 'pushover_enabled'
    </cfquery>

    <cfquery datasource="hermes">
        UPDATE system_settings SET value = <cfqueryparam cfsqltype="cf_sql_varchar" value="#newToken#">
        WHERE parameter = 'pushover_api_token'
    </cfquery>

    <cfquery datasource="hermes">
        UPDATE system_settings SET value = <cfqueryparam cfsqltype="cf_sql_varchar" value="#newKey#">
        WHERE parameter = 'pushover_user_key'
    </cfquery>

    <cfset session.m = 1>
    <cflocation url="view_system_notifications.cfm" addtoken="no">

<!--- TEST PUSHOVER --->
<cfelseif action EQ "test_pushover">

    <cfif pushover_enabled NEQ "1" OR Len(Trim(pushover_api_token)) EQ 0 OR Len(Trim(pushover_user_key)) EQ 0>
        <cfset session.m = 6>
        <cflocation url="view_system_notifications.cfm" addtoken="no">
    </cfif>

    <cftry>
        <cfhttp url="https://api.pushover.net/1/messages.json" method="POST" result="pushoverResult">
            <cfhttpparam type="formfield" name="token" value="#pushover_api_token#">
            <cfhttpparam type="formfield" name="user" value="#pushover_user_key#">
            <cfhttpparam type="formfield" name="title" value="Hermes SEG: Test Notification">
            <cfhttpparam type="formfield" name="message" value="This is a test notification from Hermes SEG. If you received this, Pushover is configured correctly!">
            <cfhttpparam type="formfield" name="priority" value="0">
            <cfhttpparam type="formfield" name="sound" value="pushover">
        </cfhttp>

        <cfif pushoverResult.statusCode CONTAINS "200">
            <cfset session.m = 7>
        <cfelse>
            <cfset session.m = 8>
            <cfset session.errordetail = pushoverResult.fileContent>
        </cfif>

        <cfcatch type="any">
            <cfset session.m = 8>
            <cfset session.errordetail = cfcatch.message>
        </cfcatch>
    </cftry>

    <cflocation url="view_system_notifications.cfm" addtoken="no">

<!--- SAVE HEALTH CHECK LIMITS --->
<cfelseif action EQ "save_health_checks">

    <cfif NOT StructKeyExists(form, "mailqueue_alert_threshold") OR NOT REFind("^[0-9]{1,6}$", Trim(form.mailqueue_alert_threshold))
          OR Trim(form.mailqueue_alert_threshold) LT 1 OR Trim(form.mailqueue_alert_threshold) GT 100000>
        <cfset session.m = 23>
        <cflocation url="view_system_notifications.cfm" addtoken="no">
    </cfif>
    <cfif NOT StructKeyExists(form, "disk_alert_threshold") OR NOT REFind("^[0-9]{1,2}$", Trim(form.disk_alert_threshold))
          OR Trim(form.disk_alert_threshold) LT 50 OR Trim(form.disk_alert_threshold) GT 98>
        <cfset session.m = 22>
        <cflocation url="view_system_notifications.cfm" addtoken="no">
    </cfif>

    <cfloop list="mailqueue_alert_threshold,disk_alert_threshold" index="hcName">
        <cfquery datasource="hermes">
        INSERT INTO system_settings (parameter, value)
        VALUES (<cfqueryparam cfsqltype="cf_sql_varchar" value="#hcName#">, <cfqueryparam cfsqltype="cf_sql_varchar" value="#Int(Trim(form[hcName]))#">)
        ON DUPLICATE KEY UPDATE value = VALUES(value)
        </cfquery>
    </cfloop>

    <cfset session.m = 21>
    <cflocation url="view_system_notifications.cfm" addtoken="no">

</cfif>

<!--- Re-read pushover_enabled after save actions --->
<cfquery name="getPushoverEnabled" datasource="hermes">
    SELECT value FROM system_settings WHERE parameter = 'pushover_enabled'
</cfquery>
<cfset pushover_enabled = getPushoverEnabled.value>

<!--- Get available notifications --->
<cfquery name="getNotifications" datasource="hermes">
    SELECT id, name, display_name, description, ofelia_job_name, enabled AS is_enabled, category
    FROM pushover_notifications ORDER BY category, display_name
</cfquery>

<cfset session.m = "">

<!--- ALERTS --->
<cfif m EQ "1">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Pushover settings saved successfully.
  </div>
</cfif>
<cfif m EQ "2">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The API Token field cannot be empty when Pushover is enabled.
  </div>
</cfif>
<cfif m EQ "3">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The User/Group Key field cannot be empty when Pushover is enabled.
  </div>
</cfif>
<cfif m EQ "4">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The API Token format is invalid. It should be 30 alphanumeric characters.
  </div>
</cfif>
<cfif m EQ "5">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The User/Group Key format is invalid. It should be 30 alphanumeric characters.
  </div>
</cfif>
<cfif m EQ "6">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Pushover must be enabled and configured before sending a test notification.
  </div>
</cfif>
<cfif m EQ "7">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Test notification sent successfully! Check your Pushover app.
  </div>
</cfif>
<cfif m EQ "8">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    <cfif StructKeyExists(session, "errordetail") AND session.errordetail is not "">
      <cfoutput>Failed to send test notification. Error: #encodeForHTML(session.errordetail)#</cfoutput>
      <cfset session.errordetail = "">
    <cfelse>
      Failed to send test notification.
    </cfif>
  </div>
</cfif>
<cfif m EQ "9">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Pushover alert switch updated.
  </div>
</cfif>
<cfif m EQ "20">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Missing required form fields.
  </div>
</cfif>
<cfif m EQ "21">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success</h4>
    Health check limits saved.
  </div>
</cfif>
<cfif m EQ "22">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The disk warning level must be a whole number from 50 to 98.
  </div>
</cfif>
<cfif m EQ "23">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The mail queue warning level must be a whole number from 1 to 100000.
  </div>
</cfif>

<!--- HEALTH CHECKS: limits, current values, schedule state, Pushover switches --->
<cfinclude template="./inc/get_health_check_settings.cfm">
<cfinclude template="./inc/get_archive_cleanup_settings.cfm">

<cfquery name="hcAdmin" datasource="hermes">
SELECT value FROM system_settings WHERE parameter = 'admin_email'
</cfquery>
<cfquery name="hcJobs" datasource="hermes">
SELECT job_name, active FROM ofelia_jobs
WHERE job_name IN ('[job-exec "hermes-health-check-mailqueue"]', '[job-exec "hermes-health-check-disk"]')
</cfquery>
<cfset hcJobOn = {mailqueue: false, disk: false}>
<cfloop query="hcJobs">
  <cfif hcJobs.active EQ 1>
    <cfif FindNoCase("mailqueue", hcJobs.job_name)><cfset hcJobOn.mailqueue = true><cfelse><cfset hcJobOn.disk = true></cfif>
  </cfif>
</cfloop>
<cfset hcNotif = {}>
<cfloop query="getNotifications">
  <cfset hcNotif[getNotifications.name] = {id: getNotifications.id, on: getNotifications.is_enabled EQ 1}>
</cfloop>
<cfset hcPushoverReady = pushover_enabled EQ "1" AND Len(Trim(pushover_api_token)) AND Len(Trim(pushover_user_key))>

<!--- Current mail queue size --->
<cfset hcQueue = "">
<cftry>
  <cfexecute name="/opt/hermes/schedule/health_check_mailqueue.sh" variable="hcQueue" timeout="20" />
  <cfset hcQueue = Trim(hcQueue)>
  <cfcatch type="any"><cfset hcQueue = ""></cfcatch>
</cftry>
<cfif NOT REFind("^[0-9]{1,9}$", hcQueue)><cfset hcQueue = ""></cfif>

<!--- Current disk usage, grouped by disk --->
<cfset dsLabels = {system: "System disk", data: "Data", archive: "Archive", vmail: "Mailboxes (Vmail)", nextcloud: "Nextcloud"}>
<cfset dsDisks = StructNew("ordered")>
<cftry>
  <cfset dsOut = "">
  <cfexecute name="/opt/hermes/scripts/disk_space_check.sh" variable="dsOut" timeout="30" />
  <cfloop list="#dsOut#" index="dsLine" delimiters="#chr(10)##chr(13)#">
    <cfset dsParts = ListToArray(dsLine, "|", true)>
    <cfif ArrayLen(dsParts) EQ 5 AND StructKeyExists(dsLabels, dsParts[1]) AND REFind("^[0-9]{1,3}$", dsParts[3])
          AND REFind("^[0-9]{1,15}$", dsParts[4]) AND REFind("^[0-9]{1,15}$", dsParts[5])>
      <cfif NOT StructKeyExists(dsDisks, dsParts[2])>
        <cfset dsDisks[dsParts[2]] = {names: [], hasArchive: false, usage: Int(dsParts[3]), sizeKb: dsParts[4], availKb: dsParts[5]}>
      </cfif>
      <cfset ArrayAppend(dsDisks[dsParts[2]].names, dsLabels[dsParts[1]])>
      <cfif dsParts[1] IS "archive"><cfset dsDisks[dsParts[2]].hasArchive = true></cfif>
    </cfif>
  </cfloop>
  <cfcatch type="any"></cfcatch>
</cftry>
<cfquery name="dsLastAlert" datasource="hermes">
SELECT MAX(last_alert) AS last_alert FROM disk_space_alerts WHERE disk <> '-error-'
</cfquery>

<!-- HEALTH CHECKS CARD -->
<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-heart-pulse"></i> Health Checks</h3>
  </div>
  <div class="card-body">
    <div class="callout callout-info mb-3">
      <cfoutput>
      <p class="mb-1"><i class="icon fas fa-info-circle"></i>
        Both checks run every 15 minutes. Their warnings are <strong>always e-mailed</strong> to the Admin E-mail Address
        (<cfif Len(Trim(hcAdmin.value))><strong>#encodeForHTML(hcAdmin.value)#</strong><cfelse><strong class="text-danger">not set</strong></cfif>,
        change it under <a href="view_system_settings.cfm">System Settings</a>), whether or not Pushover is used.
        When Pushover is set up below, a check whose Pushover switch is on also sends a push alert.</p>
      <p class="mb-0">The switches here never stop a check. To turn a check off completely, disable it under
        <a href="view_scheduled_tasks.cfm">Scheduled Tasks</a>.</p>
      </cfoutput>
    </div>

    <form method="post" autocomplete="off">
      <input type="hidden" name="action" value="save_health_checks">
      <div class="table-responsive">
      <table class="table align-middle mb-3">
        <thead><tr><th>Check</th><th>Warn when</th><th>Now</th><th>Scheduled Task</th><th>Pushover</th></tr></thead>
        <tbody>
        <cfoutput>
        <cfloop list="mailqueue,disk" index="hcKey">
          <cfset hcName = (hcKey IS "mailqueue") ? "mailqueue_check" : "disk_space_check">
          <tr>
            <td>
              <strong><cfif hcKey IS "mailqueue">Mail Queue<cfelse>Disk Space</cfif></strong><br>
              <small class="text-muted"><cfif hcKey IS "mailqueue">Repeats every 15 minutes while it lasts<cfelse>Repeats once a day; every 15 minutes from 95%</cfif></small>
            </td>
            <td style="min-width:14rem;">
              <div class="input-group input-group-sm">
                <cfif hcKey IS "mailqueue">
                  <span class="input-group-text">more than</span>
                  <input type="number" class="form-control" name="mailqueue_alert_threshold" value="#mailqueueThreshold#" min="1" max="100000" step="1" required aria-label="Mail queue warning level">
                  <span class="input-group-text">messages</span>
                <cfelse>
                  <span class="input-group-text">a disk is</span>
                  <input type="number" class="form-control" name="disk_alert_threshold" value="#diskThreshold#" min="50" max="98" step="1" required aria-label="Disk warning level">
                  <span class="input-group-text">% full</span>
                </cfif>
              </div>
              <small class="text-muted"><cfif hcKey IS "mailqueue">1 to 100000, default 20<cfelse>50 to 98, default 85</cfif></small>
            </td>
            <td>
              <cfif hcKey IS "mailqueue">
                <cfif Len(hcQueue)><span class="<cfif hcQueue GT mailqueueThreshold>text-danger fw-bold</cfif>">#hcQueue# queued</span><cfelse><span class="text-danger">could not be read</span></cfif>
              <cfelse>
                See below
              </cfif>
            </td>
            <td>
              <cfif hcJobOn[hcKey]>
                <span class="badge text-bg-success">Enabled</span>
              <cfelse>
                <a href="view_scheduled_tasks.cfm" class="badge text-bg-danger text-decoration-none">Disabled: no warnings</a>
              </cfif>
            </td>
            <td>
              <cfif NOT StructKeyExists(hcNotif, hcName)>
                <span class="text-muted">n/a</span>
              <cfelseif hcPushoverReady>
                <span style="font-size:1.5rem; cursor:pointer;" title="Turn the Pushover alert on or off" onclick="toggleNotification(#hcNotif[hcName].id#, this);">
                  <cfif hcNotif[hcName].on><i class="fas fa-toggle-on text-success"></i><cfelse><i class="fas fa-toggle-off text-secondary"></i></cfif>
                </span>
              <cfelse>
                <span class="text-muted" style="font-size:1.5rem;" title="Set up Pushover below first"><i class="fas fa-toggle-off"></i></span>
                <br><small class="text-muted">Set up Pushover below</small>
              </cfif>
            </td>
          </tr>
        </cfloop>
        </cfoutput>
        </tbody>
      </table>
      </div>

      <h6 class="mt-2">Disks</h6>
      <cfif StructIsEmpty(dsDisks)>
        <p class="text-danger">The disks could not be measured.</p>
      <cfelse>
        <table class="table table-sm mb-2">
          <thead><tr><th>Storage areas on this disk</th><th>Used</th><th>Free</th><th>Warns at</th></tr></thead>
          <tbody>
          <cfoutput>
          <cfloop collection="#dsDisks#" item="dsFs">
            <cfset dsDisk = dsDisks[dsFs]>
            <cfset dsLimit = diskThreshold>
            <cfif dsDisk.hasArchive><cfset dsLimit = Min(99, Max(diskThreshold, archiveStart + 2))></cfif>
            <tr>
              <td>#EncodeForHTML(ArrayToList(dsDisk.names, ", "))#</td>
              <td><span class="<cfif dsDisk.usage GTE dsLimit>text-danger fw-bold</cfif>">#dsDisk.usage#%</span></td>
              <td>#NumberFormat(dsDisk.availKb / 1048576, "0.0")# GB of #NumberFormat(dsDisk.sizeKb / 1048576, "0.0")# GB</td>
              <td>#dsLimit#%<cfif dsLimit NEQ diskThreshold> *</cfif></td>
            </tr>
          </cfloop>
          </cfoutput>
          </tbody>
        </table>
        <cfoutput>
        <p class="form-text mb-3">
          * The disk holding the mail archive is kept below #archiveStart#% by Mail Archive Cleanup (<a href="view_system_settings.cfm">System Settings</a>),
          which warns on its own if it cannot keep up. This check warns for that disk from 2 points above that level.
          <cfif Len(dsLastAlert.last_alert)>Last disk warning: #DateTimeFormat(dsLastAlert.last_alert, "yyyy-mm-dd HH:nn")#.</cfif>
        </p>
        </cfoutput>
      </cfif>

      <button type="submit" class="btn btn-primary"
        onclick="if(!this.form.reportValidity()){return false;}this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Saving...';this.form.submit();">
        <i class="fas fa-save"></i> Save Limits
      </button>
    </form>
  </div>
</div>

<!-- PUSHOVER SETTINGS CARD -->
<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-bell"></i> Pushover</h3>
  </div>
  <div class="card-body">
    <div class="callout callout-info mb-3">
      <p class="mb-0"><i class="icon fas fa-info-circle"></i>
        Pushover sends the health check warnings to your phone as well, in addition to the e-mail. That helps when e-mail
        delivery itself has stopped. Create a free account at <a href="https://pushover.net" target="_blank">pushover.net</a>
        and create an application to get your API Token. Use a <strong>Group Key</strong> instead of a User Key to notify multiple administrators.
      </p>
    </div>

    <form method="post" autocomplete="off">
      <input type="hidden" name="action" value="save_pushover">

      <div class="row">
        <div class="col-md-6">
          <div class="mb-3">
            <label class="form-label"><strong>Pushover Notifications</strong></label>
            <select class="form-select" name="pushover_enabled" id="pushover_enabled">
              <option value="1" <cfif pushover_enabled EQ "1">selected</cfif>>Enabled</option>
              <option value="0" <cfif pushover_enabled EQ "0">selected</cfif>>Disabled</option>
            </select>
          </div>
        </div>
      </div>

      <div id="pushover_fields" <cfif pushover_enabled EQ "0">style="display:none;"</cfif>>
        <div class="row">
          <div class="col-md-6">
            <div class="mb-3">
              <label class="form-label"><strong>API Token (Application Token)</strong></label>
              <cfoutput>
              <input type="password" class="form-control" name="pushover_api_token" value="" placeholder="<cfif Len(pushover_api_token)>Leave blank to keep current<cfelse>Enter your Pushover API Token</cfif>" maxlength="30" autocomplete="new-password">
              <cfif Len(pushover_api_token)><small class="text-muted">Current: ********************#encodeForHTML(Right(pushover_api_token, 4))#</small><br></cfif>
              </cfoutput>
              <div class="form-text">The API Token from your Pushover application (30 characters)</div>
            </div>
          </div>
          <div class="col-md-6">
            <div class="mb-3">
              <label class="form-label"><strong>User/Group Key</strong></label>
              <cfoutput>
              <input type="password" class="form-control" name="pushover_user_key" value="" placeholder="<cfif Len(pushover_user_key)>Leave blank to keep current<cfelse>Enter your Pushover User or Group Key</cfif>" maxlength="30" autocomplete="new-password">
              <cfif Len(pushover_user_key)><small class="text-muted">Current: ********************#encodeForHTML(Right(pushover_user_key, 4))#</small><br></cfif>
              </cfoutput>
              <div class="form-text">Your User Key or a Group Key to notify multiple administrators (30 characters)</div>
            </div>
          </div>
        </div>
      </div>

      <button type="submit" class="btn btn-primary"
        onclick="this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Saving...';this.form.submit();">
        <i class="fas fa-save"></i> Save Settings
      </button>
    </form>

    <cfif pushover_enabled EQ "1" AND Len(Trim(pushover_api_token)) GT 0 AND Len(Trim(pushover_user_key)) GT 0>
    <hr>
    <form method="post">
      <input type="hidden" name="action" value="test_pushover">
      <button type="submit" class="btn btn-secondary"
        onclick="this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Sending...';this.form.submit();">
        <i class="fas fa-paper-plane"></i> Send Test Notification
      </button>
    </form>
    </cfif>
  </div>
</div>


      </div>
    </div>
  </main>

  <cfinclude template="./inc/main_footer.cfm" />

</div>

<script>
$('#pushover_enabled').on('change', function() {
  if ($(this).val() === '1') {
    $('#pushover_fields').slideDown();
  } else {
    $('#pushover_fields').slideUp();
  }
});

var _toggleSubmitting = false;
function toggleNotification(notifId, el) {
  if (_toggleSubmitting) return;
  _toggleSubmitting = true;
  if (el) el.style.opacity = '0.5';

  var f = document.createElement('form');
  f.method = 'POST';
  f.setAttribute('action', 'view_system_notifications.cfm');
  f.style.display = 'none';

  var a = document.createElement('input');
  a.type = 'hidden';
  a.name = 'form_action';
  a.value = 'toggle_notification';
  f.appendChild(a);

  var n = document.createElement('input');
  n.type = 'hidden';
  n.name = 'notification_id';
  n.value = notifId;
  f.appendChild(n);

  document.body.appendChild(f);
  f.submit();
}
</script>

</body>
</html>
