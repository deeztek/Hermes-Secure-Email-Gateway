<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

MAIL IMPORT ACTION HANDLERS (#356)

add_import, edit_import, run_import, stop_import, delete_import. Every branch ends in
cflocation. Nothing here talks to the source server: schedule/mail_import.cfm
starts queued jobs within a minute. Test Connection is mail_import_test.cfm.
--->

<cfset miPage = "view_mail_import.cfm">

<cfif ListFind("add_import,edit_import", action)>

  <!--- All input checks live in mail_import_validate.cfm, shared with Test
       Connection. --->
  <cfinclude template="mail_import_validate.cfm">
  <cfif miErr NEQ 0>
    <cfset session.m = miErr>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <!--- Two syncs into one mailbox at once would fight over its lock. --->
  <cfquery name="checkOpenJob" datasource="hermes">
    SELECT id FROM mail_import_jobs
    WHERE mailbox_id = <cfqueryparam value="#theMailboxId#" cfsqltype="cf_sql_integer">
      AND status IN ('queued','running','failed')
      <cfif isEdit>AND id <> <cfqueryparam value="#editJob.id#" cfsqltype="cf_sql_integer"></cfif>
  </cfquery>
  <cfif checkOpenJob.recordcount GT 0>
    <cfset session.m = 14>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <cffile action="read" file="/opt/hermes/keys/hermes.key" variable="hermesKey" charset="utf-8">
  <cfset encryptedPass = Len(thePass) ? encrypt(thePass, hermesKey, "AES", "Base64") : "">
  <cfset encryptedDavPass = Len(theDavPass) ? encrypt(theDavPass, hermesKey, "AES", "Base64") : "">

  <cfif isEdit>
    <!--- Saving queues the job, so an edit also re-runs a finished one. --->
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs SET
        source_host = <cfqueryparam value="#theHost#" cfsqltype="cf_sql_varchar">,
        source_port = <cfqueryparam value="#Val(thePort)#" cfsqltype="cf_sql_integer">,
        source_ssl = <cfqueryparam value="#theSsl#" cfsqltype="cf_sql_varchar">,
        verify_cert = <cfqueryparam value="#theVerify#" cfsqltype="cf_sql_tinyint">,
        source_username = <cfqueryparam value="#theUser#" cfsqltype="cf_sql_varchar">,
        <cfif Len(encryptedPass)>source_password = <cfqueryparam value="#encryptedPass#" cfsqltype="cf_sql_longvarchar">,</cfif>
        exclude_folders = <cfqueryparam value="#theExcludes#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(theExcludes)#">,
        folder_prefix = <cfqueryparam value="#thePrefix#" cfsqltype="cf_sql_varchar" null="#NOT Len(thePrefix)#">,
        imapc_features = <cfqueryparam value="#cleanFeatures#" cfsqltype="cf_sql_varchar" null="#NOT Len(cleanFeatures)#">,
        since_days = <cfqueryparam value="#Val(theSince)#" cfsqltype="cf_sql_integer">,
        max_message_mb = <cfqueryparam value="#Val(theMaxMb)#" cfsqltype="cf_sql_integer">,
        io_timeout = <cfqueryparam value="#Val(theTimeout)#" cfsqltype="cf_sql_integer">,
        mode = <cfqueryparam value="#theMode#" cfsqltype="cf_sql_varchar">,
        interval_minutes = <cfqueryparam value="#Val(theInterval)#" cfsqltype="cf_sql_integer">,
        dav_enabled = <cfqueryparam value="#theDav#" cfsqltype="cf_sql_tinyint">,
        dav_url = <cfqueryparam value="#theDavUrl#" cfsqltype="cf_sql_varchar" null="#NOT Len(theDavUrl)#">,
        carddav_url = <cfqueryparam value="#theCardUrl#" cfsqltype="cf_sql_varchar" null="#NOT Len(theCardUrl)#">,
        dav_username = <cfqueryparam value="#theDavUser#" cfsqltype="cf_sql_varchar" null="#NOT Len(theDavUser)#">,
        dav_selection = <cfqueryparam value="#theDavSelection#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(theDavSelection)#">,
        <!--- A blank DAV username drops any stored DAV password; a blank DAV
             password with a username keeps the stored one. --->
        <cfif NOT Len(theDavUser)>dav_password = NULL,
        <cfelseif Len(encryptedDavPass)>dav_password = <cfqueryparam value="#encryptedDavPass#" cfsqltype="cf_sql_longvarchar">,</cfif>
        status = 'queued',
        next_run_at = NOW(),
        last_error = NULL
      WHERE id = <cfqueryparam value="#editJob.id#" cfsqltype="cf_sql_integer">
        AND status <> 'running'
    </cfquery>
    <cfset session.m = 5>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <cfquery datasource="hermes">
    INSERT INTO mail_import_jobs
      (mailbox_id, source_host, source_port, source_ssl, verify_cert, source_username, source_password,
       exclude_folders, folder_prefix, imapc_features, since_days, max_message_mb, io_timeout,
       mode, interval_minutes, dav_enabled, dav_url, carddav_url, dav_username, dav_password, dav_selection, status, next_run_at)
    VALUES (
      <cfqueryparam value="#theMailboxId#" cfsqltype="cf_sql_integer">,
      <cfqueryparam value="#theHost#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#Val(thePort)#" cfsqltype="cf_sql_integer">,
      <cfqueryparam value="#theSsl#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#theVerify#" cfsqltype="cf_sql_tinyint">,
      <cfqueryparam value="#theUser#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#encryptedPass#" cfsqltype="cf_sql_longvarchar">,
      <cfqueryparam value="#theExcludes#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(theExcludes)#">,
      <cfqueryparam value="#thePrefix#" cfsqltype="cf_sql_varchar" null="#NOT Len(thePrefix)#">,
      <cfqueryparam value="#cleanFeatures#" cfsqltype="cf_sql_varchar" null="#NOT Len(cleanFeatures)#">,
      <cfqueryparam value="#Val(theSince)#" cfsqltype="cf_sql_integer">,
      <cfqueryparam value="#Val(theMaxMb)#" cfsqltype="cf_sql_integer">,
      <cfqueryparam value="#Val(theTimeout)#" cfsqltype="cf_sql_integer">,
      <cfqueryparam value="#theMode#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#Val(theInterval)#" cfsqltype="cf_sql_integer">,
      <cfqueryparam value="#theDav#" cfsqltype="cf_sql_tinyint">,
      <cfqueryparam value="#theDavUrl#" cfsqltype="cf_sql_varchar" null="#NOT Len(theDavUrl)#">,
      <cfqueryparam value="#theCardUrl#" cfsqltype="cf_sql_varchar" null="#NOT Len(theCardUrl)#">,
      <cfqueryparam value="#theDavUser#" cfsqltype="cf_sql_varchar" null="#NOT Len(theDavUser)#">,
      <cfqueryparam value="#encryptedDavPass#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(encryptedDavPass)#">,
      <cfqueryparam value="#theDavSelection#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(theDavSelection)#">,
      'queued',
      NOW()
    )
  </cfquery>

  <cfset session.m = 1>
  <cflocation url="#miPage#" addtoken="no">

</cfif>

<!--- The other three act on an existing job. --->
<cfif ListFind("run_import,stop_import,delete_import", action)>

  <cfif NOT StructKeyExists(form, "job_id") OR NOT IsNumeric(form.job_id)>
    <cfset session.m = 20>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <cfquery name="getJob" datasource="hermes">
    SELECT id, status, source_password
    FROM mail_import_jobs
    WHERE id = <cfqueryparam value="#form.job_id#" cfsqltype="cf_sql_integer">
  </cfquery>
  <cfif getJob.recordcount LT 1>
    <cfset session.m = 21>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <cfif action is "run_import">
    <cfif NOT ListFind("queued,failed", getJob.status) OR NOT Len(getJob.source_password)>
      <cfset session.m = 22>
      <cflocation url="#miPage#" addtoken="no">
    </cfif>
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs SET status = 'queued', next_run_at = NOW()
       WHERE id = <cfqueryparam value="#getJob.id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfset session.m = 2>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <cfif action is "stop_import">
    <cfif getJob.status EQ "running">
      <cfquery name="getOpenRun" datasource="hermes">
        SELECT id, token, phase, dav_token FROM mail_import_runs
        WHERE job_id = <cfqueryparam value="#getJob.id#" cfsqltype="cf_sql_integer">
          AND ended_at IS NULL
      </cfquery>
      <cfloop query="getOpenRun">
        <cftry>
          <cfif getOpenRun.phase EQ "dav" AND REFind("^[a-z0-9]{32}$", getOpenRun.dav_token)>
            <cfexecute name="/usr/local/bin/docker"
                arguments="exec -u www-data hermes_nextcloud /bin/bash /opt/hermes/scripts/dav_import_run.sh stop #getOpenRun.dav_token#"
                variable="stopOut" timeout="30"></cfexecute>
            <cfloop list="status,log" index="stateExt">
              <cfset statePath = "/opt/hermes/tmp/dav_import/" & getOpenRun.dav_token & "." & stateExt>
              <cftry><cfif FileExists(statePath)><cffile action="delete" file="#statePath#"></cfif><cfcatch></cfcatch></cftry>
            </cfloop>
          <cfelse>
            <cfexecute name="/usr/local/bin/docker"
                arguments="exec hermes_dovecot /bin/bash /scripts/mail_import_run.sh stop #getOpenRun.token#"
                variable="stopOut" timeout="30"></cfexecute>
          </cfif>
          <cfcatch></cfcatch>
        </cftry>
        <cfquery datasource="hermes">
          UPDATE mail_import_runs
             SET ended_at = NOW(), error_text = 'Stopped by the administrator.'
           WHERE id = <cfqueryparam value="#getOpenRun.id#" cfsqltype="cf_sql_integer">
        </cfquery>
        <cfloop list="status,log" index="stateExt">
          <cfset statePath = "/servicelogs/dovecot/mail_import/" & getOpenRun.token & "." & stateExt>
          <cftry><cfif FileExists(statePath)><cffile action="delete" file="#statePath#"></cfif><cfcatch></cfcatch></cftry>
        </cfloop>
      </cfloop>
    </cfif>
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs
         SET status = 'stopped', next_run_at = NULL, source_password = NULL, dav_password = NULL
       WHERE id = <cfqueryparam value="#getJob.id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfset session.m = 3>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

  <cfif action is "delete_import">
    <cfif getJob.status EQ "running">
      <cfset session.m = 23>
      <cflocation url="#miPage#" addtoken="no">
    </cfif>
    <cfquery datasource="hermes">
      DELETE FROM mail_import_runs WHERE job_id = <cfqueryparam value="#getJob.id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfquery datasource="hermes">
      DELETE FROM mail_import_jobs WHERE id = <cfqueryparam value="#getJob.id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfset session.m = 4>
    <cflocation url="#miPage#" addtoken="no">
  </cfif>

</cfif>
