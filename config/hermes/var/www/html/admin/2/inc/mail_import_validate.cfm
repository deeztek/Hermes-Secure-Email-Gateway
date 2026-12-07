<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

MAIL IMPORT FORM VALIDATION (#356, #418)

Shared by the Save actions in mail_import_actions.cfm and by Test Connection
(mail_import_test.cfm), so both accept exactly the same input. Reads `form` and
`action` ("add_import" or "edit_import"). Never redirects: it sets miErr to a
message number of view_mail_import.cfm (0 = valid) and, when valid:

  isEdit, editJob (edit only), theMailboxId, checkMailbox (username, quota,
  nextcloud_enabled), theHost, thePort, theSsl, theVerify, theUser, thePass,
  keepPass, thePrefix, theExcludes, cleanFeatures, theSince, theMaxMb,
  theTimeout, theMode, theInterval, theDav, theDavUrl, theCardUrl,
  theDavUser, theDavPass, keepDavPass, theDavSelection

The switches are a fixed allowlist rather than free text, because they end up
in a config file used by a root doveadm command.
--->

<cfset miErr = 0>
<cfset miFeatureAllowlist = "no-examine,no-qresync,no-modseq,zimbra-workarounds,fetch-msn-workarounds">
<cfset isEdit = (action is "edit_import")>

<cfif NOT StructKeyExists(form, "source_host")
      OR NOT StructKeyExists(form, "source_username") OR NOT StructKeyExists(form, "source_password")
      OR (isEdit AND (NOT StructKeyExists(form, "job_id") OR NOT IsNumeric(form.job_id)))
      OR (NOT isEdit AND NOT StructKeyExists(form, "mailbox_id"))>
  <cfset miErr = 20>
</cfif>

<!--- An edit keeps its mailbox. Changing a running job would leave the worker
     on the old settings. --->
<cfif miErr EQ 0>
  <cfif isEdit>
    <cfquery name="editJob" datasource="hermes">
      SELECT id, mailbox_id, status, source_password, dav_password
      FROM mail_import_jobs
      WHERE id = <cfqueryparam value="#form.job_id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfif editJob.recordcount LT 1>
      <cfset miErr = 21>
    <cfelseif editJob.status EQ "running">
      <cfset miErr = 24>
    <cfelse>
      <cfset theMailboxId = Val(editJob.mailbox_id)>
    </cfif>
  <cfelse>
    <cfset theMailboxId = Val(form.mailbox_id)>
  </cfif>
</cfif>

<cfif miErr EQ 0>
  <cfset theHost = Trim(form.source_host)>
  <cfset thePort = StructKeyExists(form, "source_port") ? Trim(form.source_port) : "">
  <cfset theSsl = StructKeyExists(form, "source_ssl") ? Trim(form.source_ssl) : "">
  <cfset theUser = Trim(form.source_username)>
  <cfset thePass = form.source_password>
  <cfset thePrefix = StructKeyExists(form, "folder_prefix") ? Trim(form.folder_prefix) : "">
  <cfset theExcludes = StructKeyExists(form, "exclude_folders") ? Trim(form.exclude_folders) : "">
  <cfset theFeatures = StructKeyExists(form, "imapc_features") ? form.imapc_features : "">
  <cfset theSince = StructKeyExists(form, "since_days") ? Trim(form.since_days) : "0">
  <cfset theMaxMb = StructKeyExists(form, "max_message_mb") ? Trim(form.max_message_mb) : "0">
  <cfset theTimeout = StructKeyExists(form, "io_timeout") ? Trim(form.io_timeout) : "600">
  <cfset theMode = StructKeyExists(form, "mode") ? Trim(form.mode) : "once">
  <cfset theInterval = StructKeyExists(form, "interval_minutes") ? Trim(form.interval_minutes) : "60">
  <cfset theVerify = StructKeyExists(form, "verify_cert") ? 1 : 0>
  <cfset theDav = StructKeyExists(form, "dav_enabled") ? 1 : 0>
  <cfset theDavUrl = StructKeyExists(form, "dav_url") ? Trim(form.dav_url) : "">
  <cfset theCardUrl = StructKeyExists(form, "carddav_url") ? Trim(form.carddav_url) : "">
  <cfset theDavUser = StructKeyExists(form, "dav_username") ? Trim(form.dav_username) : "">
  <cfset theDavPass = StructKeyExists(form, "dav_password") ? form.dav_password : "">
  <cfset theDavSelectionRaw = StructKeyExists(form, "dav_selection") ? form.dav_selection : "">

  <!--- A blank password on an edit keeps the stored one, if there still is one. --->
  <cfset keepPass = isEdit AND NOT Len(thePass) AND Len(editJob.source_password) GT 0>

  <cfif NOT REFind("^[A-Za-z0-9._-]{1,255}$", theHost)
        OR NOT REFind("^[0-9]{1,5}$", thePort) OR Val(thePort) LT 1 OR Val(thePort) GT 65535
        OR NOT ListFind("imaps,starttls,no", theSsl)>
    <cfset miErr = 10>
  <cfelseif NOT Len(theUser) OR Len(theUser) GT 255 OR (NOT Len(thePass) AND NOT keepPass)
        OR REFind("[\r\n]", theUser) OR REFind("[\r\n]", thePass)>
    <cfset miErr = 11>
  <!--- REFind returns 0 on an empty string whatever the pattern, so a blank
       prefix has to be let through before the check. --->
  <cfelseif (Len(thePrefix) AND NOT REFind("^[A-Za-z0-9._/-]{1,100}$", thePrefix))
        OR NOT REFind("^[0-9]{1,5}$", theSince)
        OR NOT REFind("^[0-9]{1,6}$", theMaxMb)
        OR NOT REFind("^[0-9]{2,5}$", theTimeout) OR Val(theTimeout) LT 30
        OR NOT ListFind("once,repeat", theMode)
        OR (theMode EQ "repeat" AND (NOT REFind("^[0-9]{2,5}$", theInterval) OR Val(theInterval) LT 15))>
    <cfset miErr = 12>
  <!--- One folder per line; line breaks are the separator, any other
       control character is refused. --->
  <cfelseif Len(theExcludes) GT 4000 OR REFind("[\x00-\x09\x0B\x0C\x0E-\x1F\x7F]", theExcludes)>
    <cfset miErr = 18>
  </cfif>
</cfif>

<cfif miErr EQ 0>
  <cfif theMode EQ "once">
    <cfset theInterval = 60>
  </cfif>

  <!--- Calendars and contacts (#418). The URLs and the login go to the
       importer in a job file read line by line, so no line breaks; the URLs
       also no spaces, and only http(s). A blank DAV username means the mail
       login is used, and no DAV password is kept. --->
  <cfset davUrlPattern = "^https?://[A-Za-z0-9._~:/?##@!$&()*+,;=%-]{1,500}$">
  <cfset keepDavPass = false>
  <!--- Ticked / unticked calendars and address books: "+path" or "-path" per
       line, paths as the importer encodes them (plain ASCII). --->
  <cfset theDavSelection = "">
  <cfset selectionCount = 0>
  <cfloop list="#theDavSelectionRaw#" delimiters="#Chr(10)##Chr(13)#" index="selLine">
    <cfif Len(Trim(selLine))>
      <cfset selectionCount = selectionCount + 1>
      <cfif NOT REFind("^[+-]/[A-Za-z0-9._~%/-]{0,500}$", Trim(selLine)) OR selectionCount GT 200>
        <cfset miErr = 15>
      <cfelse>
        <cfset theDavSelection = ListAppend(theDavSelection, Trim(selLine), Chr(10))>
      </cfif>
    </cfif>
  </cfloop>
  <cfif miErr NEQ 0>
  <cfelseif theDav EQ 1>
    <cfif NOT REFind(davUrlPattern, theDavUrl) OR (Len(theCardUrl) AND NOT REFind(davUrlPattern, theCardUrl))>
      <cfset miErr = 15>
    <cfelseif Len(theDavUser)>
      <cfset keepDavPass = isEdit AND NOT Len(theDavPass) AND Len(editJob.dav_password) GT 0>
      <cfif Len(theDavUser) GT 255 OR REFind("[\r\n]", theDavUser) OR REFind("[\r\n]", theDavPass)
            OR (NOT Len(theDavPass) AND NOT keepDavPass)>
        <cfset miErr = 17>
      </cfif>
    <cfelse>
      <cfset theDavPass = "">
    </cfif>
  <cfelse>
    <cfset theDavUrl = "">
    <cfset theCardUrl = "">
    <cfset theDavUser = "">
    <cfset theDavPass = "">
    <cfset theDavSelection = "">
  </cfif>
</cfif>

<cfif miErr EQ 0>
  <cfset cleanFeatures = "">
  <cfloop list="#theFeatures#" index="oneFeature">
    <cfif ListFind(miFeatureAllowlist, Trim(oneFeature))>
      <cfset cleanFeatures = ListAppend(cleanFeatures, Trim(oneFeature), " ")>
    </cfif>
  </cfloop>

  <cfquery name="checkMailbox" datasource="hermes">
    SELECT id, username, quota, nextcloud_enabled FROM mailboxes
    WHERE id = <cfqueryparam value="#theMailboxId#" cfsqltype="cf_sql_integer">
      AND active = 1
      AND mailbox_type = 'user'
  </cfquery>
  <cfif checkMailbox.recordcount LT 1>
    <cfset miErr = 13>
  <cfelseif theDav EQ 1 AND Val(checkMailbox.nextcloud_enabled) NEQ 1>
    <cfset miErr = 16>
  </cfif>
</cfif>
