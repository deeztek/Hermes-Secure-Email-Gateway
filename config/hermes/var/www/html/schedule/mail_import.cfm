<!---
  mail_import.cfm (#356)

  Called every minute by the Ofelia job 'hermes-mail-import'. It does two short
  things and returns; the import itself runs detached inside hermes_dovecot
  (config/dovecot-2.4/scripts/mail_import_run.sh), because an import can take
  hours and no request should stay open for it.

  1. Record finished runs. The runner leaves <token>.status in the dovecot_logs
     volume. A run with no status file and no live process died, usually
     because the container restarted, and is marked failed.

  2. Start due jobs, up to maxConcurrent, so imports do not starve live mail.

  CALENDARS AND CONTACTS (#418). A job with dav_enabled runs in two phases in
  one run row. When the mail part has finished cleanly, step 1 starts the
  calendar and contact importer in hermes_nextcloud
  (/opt/hermes/scripts/dav_import_run.sh) instead of closing the run, and sets
  phase = 'dav'. The job stays running until that part reports back through
  /opt/hermes/tmp/dav_import/<token>.status. A rejected DAV login fails the
  run; it is never recorded as "0 imported".

  THE SOURCE PASSWORD: decrypted here into a local variable, passed to the
  runner over stdin through a mode 600 file that is deleted straight after, and
  cleared from mail_import_jobs when a job finishes. Lucee's cfexecute cannot
  write to stdin and an argument would show in the process list. It must never
  appear in an -o option. A failed job keeps it so Run Now can retry, until the
  administrator stops or deletes the job.
--->

<cfsetting requesttimeout="120">

<cfset stateDir = "/servicelogs/dovecot/mail_import">
<cfset davStateDir = "/opt/hermes/tmp/dav_import">
<cfset maxConcurrent = 2>

<cftry>
  <cffile action="read" file="/opt/hermes/keys/hermes.key" variable="hermesKey" charset="utf-8">
  <cfcatch>
    <cfoutput>FATAL: cannot read /opt/hermes/keys/hermes.key -- #cfcatch.message#</cfoutput>
    <cfabort>
  </cfcatch>
</cftry>

<cffunction name="miNotify" returntype="void" output="false">
  <cfargument name="target" type="string" required="true">
  <cfargument name="sourceHost" type="string" required="true">
  <cfargument name="message" type="string" required="true">
  <cftry>
    <cfquery name="local.getpostmaster" datasource="hermes">
      SELECT value FROM system_settings WHERE parameter='postmaster'
    </cfquery>
    <cfquery name="local.getadmin" datasource="hermes">
      SELECT value FROM system_settings WHERE parameter='admin_email'
    </cfquery>
    <cfmail from="#local.getpostmaster.value#" to="#local.getadmin.value#" server="hermes_postfix_dkim" subject="[Hermes SEG] Mail Import Failed: #arguments.target#" port="10026" type="html">
      <div align="center">
        <b>*** Please do not reply to this e-mail. This mailbox is not monitored ***</b><br><br>
        <h2>Hermes SEG Mail Import Failed</h2>
        The import from #HTMLEditFormat(arguments.sourceHost)# into #HTMLEditFormat(arguments.target)# failed.<br><br>
        #HTMLEditFormat(arguments.message)#<br><br>
        See Email Server &gt; Mail Import in the console.
      </div>
    </cfmail>
    <cfcatch></cfcatch>
  </cftry>
</cffunction>

<cffunction name="miErrorText" returntype="string" output="false">
  <cfargument name="logPath" type="string" required="true">
  <cfset var raw = "">
  <cfset var kept = []>
  <cfset var line = "">
  <cfif NOT FileExists(arguments.logPath)>
    <cfreturn "">
  </cfif>
  <cffile action="read" file="#arguments.logPath#" variable="raw" charset="utf-8">
  <cfloop list="#raw#" delimiters="#Chr(10)#" index="line">
    <cfif FindNoCase("error", line) OR FindNoCase("fatal", line)>
      <cfset ArrayAppend(kept, Trim(line))>
    </cfif>
  </cfloop>
  <cfif ArrayLen(kept) GT 10>
    <cfset kept = ArraySlice(kept, ArrayLen(kept) - 9, 10)>
  </cfif>
  <cfreturn Left(ArrayToList(kept, Chr(10)), 2000)>
</cffunction>

<!--- Start the calendar and contact part of a run (#418). Returns "" on
     success, else the error. The password goes over stdin through a mode 600
     file deleted straight after, the same as the mail part. --->
<cffunction name="miStartDav" returntype="string" output="false">
  <cfargument name="job" type="struct" required="true">
  <cfargument name="davToken" type="string" required="true">
  <cfset var inPath = "/opt/hermes/tmp/" & arguments.davToken & "_dav.in">
  <cfset var shPath = "/opt/hermes/tmp/" & arguments.davToken & "_dav.sh">
  <cfset var lines = []>
  <cfset var out = "">
  <cfset var err = "">
  <cfset var sourcePass = "">
  <cfset var davUser = "">
  <cfset var selLine = "">
  <cftry>
    <cfif NOT Len(arguments.job.source_password)>
      <cfthrow message="the source password is no longer stored. Edit the import and enter it again.">
    </cfif>
    <cfif Val(arguments.job.nextcloud_enabled) NEQ 1>
      <cfthrow message="Nextcloud is turned off for this mailbox.">
    </cfif>
    <!--- A separate DAV login, when the job has one, else the mail login. --->
    <cfif Len(arguments.job.dav_username) AND Len(arguments.job.dav_password)>
      <cfset sourcePass = decrypt(Trim(arguments.job.dav_password), hermesKey, "AES", "Base64")>
      <cfset davUser = arguments.job.dav_username>
    <cfelse>
      <cfset sourcePass = decrypt(Trim(arguments.job.source_password), hermesKey, "AES", "Base64")>
      <cfset davUser = arguments.job.source_username>
    </cfif>
    <cfset ArrayAppend(lines, "CALDAV=" & arguments.job.dav_url)>
    <cfset ArrayAppend(lines, "CARDDAV=" & arguments.job.carddav_url)>
    <cfset ArrayAppend(lines, "VERIFY=" & (Val(arguments.job.verify_cert) EQ 1 ? "yes" : "no"))>
    <cfset ArrayAppend(lines, "TARGET=" & arguments.job.username)>
    <cfset ArrayAppend(lines, "USER=" & davUser)>
    <cfset ArrayAppend(lines, "PASS=" & sourcePass)>
    <cfloop list="#arguments.job.dav_selection#" delimiters="#Chr(10)##Chr(13)#" index="selLine">
      <cfif Len(Trim(selLine))><cfset ArrayAppend(lines, "SELECT=" & Trim(selLine))></cfif>
    </cfloop>
    <!--- The state directory is shared through /opt/hermes and must be
         writable by www-data, which runs the importer. --->
    <cffile action="write" file="#shPath#" charset="utf-8" mode="700"
        output="/usr/local/bin/docker exec hermes_nextcloud sh -c 'mkdir -p #davStateDir# && chown www-data:www-data #davStateDir# && chmod 755 #davStateDir#' 2>&1#Chr(10)#/usr/local/bin/docker exec -i -u www-data hermes_nextcloud /bin/bash /opt/hermes/scripts/dav_import_run.sh start #arguments.davToken# < #inPath# 2>&1">
    <cffile action="write" file="#inPath#" output="#ArrayToList(lines, Chr(10))#" charset="utf-8" mode="600" addNewLine="yes">
    <cfexecute name="/bin/bash" arguments="#shPath#" variable="out" timeout="60"></cfexecute>
    <cfif NOT Find("started", out)>
      <cfthrow message="the importer did not start: #Left(out, 500)#">
    </cfif>
    <cfcatch>
      <cfset err = cfcatch.message>
    </cfcatch>
  </cftry>
  <cftry><cfif FileExists(inPath)><cffile action="delete" file="#inPath#"></cfif><cfcatch></cfcatch></cftry>
  <cftry><cfif FileExists(shPath)><cffile action="delete" file="#shPath#"></cfif><cfcatch></cfcatch></cftry>
  <cfset sourcePass = "">
  <cfreturn err>
</cffunction>

<!--- Read a key=value status file into the keys of `into`. --->
<cffunction name="miReadStatus" returntype="void" output="false">
  <cfargument name="path" type="string" required="true">
  <cfargument name="into" type="struct" required="true">
  <cfset var raw = "">
  <cfset var line = "">
  <cfset var key = "">
  <cffile action="read" file="#arguments.path#" variable="raw" charset="utf-8">
  <cfloop list="#raw#" delimiters="#Chr(10)#" index="line">
    <cfset key = ListFirst(line, "=")>
    <cfif StructKeyExists(arguments.into, key)>
      <cfset arguments.into[key] = ListLen(line, "=") GT 1 ? ListRest(line, "=") : "">
    </cfif>
  </cfloop>
</cffunction>

<!--- ================================================================
     1. RECORD FINISHED RUNS
     ================================================================ --->
<cfquery name="openRuns" datasource="hermes">
  SELECT r.id AS run_id, r.job_id, r.token, r.phase, r.dav_token,
         j.mode, j.interval_minutes, j.source_host, j.source_username, j.source_password, j.verify_cert,
         j.dav_enabled, j.dav_url, j.carddav_url, j.dav_username, j.dav_password, j.dav_selection,
         m.username, m.nextcloud_enabled
  FROM mail_import_runs r
  INNER JOIN mail_import_jobs j ON j.id = r.job_id
  LEFT JOIN mailboxes m ON m.id = j.mailbox_id
  WHERE r.ended_at IS NULL
</cfquery>

<cfloop query="openRuns">
  <cfset runError = "">

  <cfif openRuns.phase EQ "dav">
    <!--- ---- Calendar and contact part (#418) ---- --->
    <cfset davOk = REFind("^[a-z0-9]{32}$", openRuns.dav_token) GT 0>
    <cfset davStatusPath = davStateDir & "/" & openRuns.dav_token & ".status">
    <cfset davLogPath = davStateDir & "/" & openRuns.dav_token & ".log">
    <cfif davOk AND NOT FileExists(davStatusPath)>
      <cfset aliveOut = "">
      <cftry>
        <cfexecute name="/usr/local/bin/docker"
            arguments="exec -u www-data hermes_nextcloud /bin/bash /opt/hermes/scripts/dav_import_run.sh alive #openRuns.dav_token#"
            variable="aliveOut" timeout="30"></cfexecute>
        <cfcatch><cfset aliveOut = "alive"></cfcatch>
      </cftry>
      <cfif Find("alive", aliveOut)>
        <cfcontinue>
      </cfif>
    </cfif>

    <cfset dav = {"exit" = -1, "reason" = "", "calendars" = "", "events_created" = "", "events_skipped" = "", "events_failed" = "",
                  "addressbooks" = "", "contacts_created" = "", "contacts_skipped" = "", "contacts_failed" = ""}>
    <cfif davOk AND FileExists(davStatusPath)>
      <cfset miReadStatus(davStatusPath, dav)>
      <cfif Val(dav.exit) EQ 2>
        <cfset runError = "Mail was imported, but the DAV server rejected the username or password, so no calendars or contacts were imported. Check the DAV URL and the source password.">
      <cfelseif Val(dav.exit) NEQ 0>
        <cfset runError = "Mail was imported, but calendars and contacts were not: " & dav.reason>
      </cfif>
    <cfelse>
      <cfset runError = "Mail was imported, but the calendar and contact import stopped unexpectedly, usually because hermes_nextcloud restarted. Use Run Now to continue; nothing is imported twice.">
    </cfif>

    <cfquery datasource="hermes">
      UPDATE mail_import_runs
         SET ended_at = NOW(),
             exit_code = <cfqueryparam value="#Val(dav.exit)#" cfsqltype="cf_sql_integer">,
             calendars_found = <cfqueryparam value="#dav.calendars#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.calendars)#">,
             events_created = <cfqueryparam value="#dav.events_created#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.events_created)#">,
             events_skipped = <cfqueryparam value="#dav.events_skipped#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.events_skipped)#">,
             events_failed = <cfqueryparam value="#dav.events_failed#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.events_failed)#">,
             addressbooks_found = <cfqueryparam value="#dav.addressbooks#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.addressbooks)#">,
             contacts_created = <cfqueryparam value="#dav.contacts_created#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.contacts_created)#">,
             contacts_skipped = <cfqueryparam value="#dav.contacts_skipped#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.contacts_skipped)#">,
             contacts_failed = <cfqueryparam value="#dav.contacts_failed#" cfsqltype="cf_sql_integer" null="#NOT IsNumeric(dav.contacts_failed)#">,
             error_text = <cfqueryparam value="#runError#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(runError)#">
       WHERE id = <cfqueryparam value="#openRuns.run_id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfif davOk>
      <cftry><cfif FileExists(davStatusPath)><cffile action="delete" file="#davStatusPath#"></cfif><cfcatch></cfcatch></cftry>
      <cftry><cfif FileExists(davLogPath)><cffile action="delete" file="#davLogPath#"></cfif><cfcatch></cfcatch></cftry>
    </cfif>

  <cfelse>
    <!--- ---- Mail part ---- --->
    <cfset statusPath = stateDir & "/" & openRuns.token & ".status">
    <cfset logPath = stateDir & "/" & openRuns.token & ".log">
    <cfset result = {"exit" = -1, "before" = "", "after" = "", "reason" = ""}>
    <cfset haveResult = false>

    <cfif NOT FileExists(statusPath)>
      <cfset aliveOut = "">
      <cftry>
        <cfexecute name="/usr/local/bin/docker"
            arguments="exec hermes_dovecot /bin/bash /scripts/mail_import_run.sh alive #openRuns.token#"
            variable="aliveOut" timeout="30"></cfexecute>
        <cfcatch><cfset aliveOut = "alive"></cfcatch>
      </cftry>
      <cfif Find("alive", aliveOut)>
        <cfcontinue>
      </cfif>
    </cfif>

    <!--- Read again: the run may have finished between the two checks. --->
    <cfif FileExists(statusPath)>
      <cfset miReadStatus(statusPath, result)>
      <cfset haveResult = true>
    </cfif>

    <cfif NOT haveResult>
      <cfset runError = "The import stopped unexpectedly, usually because hermes_dovecot restarted. Mail copied so far is kept. Use Run Now to continue.">
    <cfelseif Val(result.exit) EQ 70 AND Left(result.reason, 17) EQ "source_too_large:">
      <cfset runError = "The source account is about " & NumberFormat(Val(ListLast(result.reason, ":")) / 1048576, "9") & " MB, which is more than the mailbox quota. Nothing was copied. Raise the quota, then use Run Now.">
    <cfelseif Val(result.exit) NEQ 0>
      <cfset runError = miErrorText(logPath)>
      <cfif NOT Len(runError)>
        <cfset runError = "doveadm exited with code " & Val(result.exit) & ".">
      </cfif>
    </cfif>

    <!--- Mail finished cleanly and the job also imports calendars and
         contacts: hand the run to that part instead of closing it. --->
    <cfset handedOff = false>
    <cfif NOT Len(runError) AND Val(openRuns.dav_enabled) EQ 1 AND Len(openRuns.dav_url)>
      <cfset davToken = LCase(Replace(CreateUUID(), "-", "", "all"))>
      <cfset davStartError = miStartDav({
          "source_password": openRuns.source_password, "nextcloud_enabled": openRuns.nextcloud_enabled,
          "dav_url": openRuns.dav_url, "carddav_url": openRuns.carddav_url, "verify_cert": openRuns.verify_cert,
          "username": openRuns.username, "source_username": openRuns.source_username,
          "dav_username": openRuns.dav_username, "dav_password": openRuns.dav_password,
          "dav_selection": openRuns.dav_selection}, davToken)>
      <cfif Len(davStartError)>
        <cfset runError = "Mail was imported, but calendars and contacts were not: " & davStartError>
      <cfelse>
        <cfset handedOff = true>
        <cfquery datasource="hermes">
          UPDATE mail_import_runs
             SET phase = 'dav',
                 dav_token = <cfqueryparam value="#davToken#" cfsqltype="cf_sql_char">,
                 messages_before = <cfqueryparam value="#result.before#" cfsqltype="cf_sql_bigint" null="#NOT IsNumeric(result.before)#">,
                 messages_after = <cfqueryparam value="#result.after#" cfsqltype="cf_sql_bigint" null="#NOT IsNumeric(result.after)#">
           WHERE id = <cfqueryparam value="#openRuns.run_id#" cfsqltype="cf_sql_integer">
        </cfquery>
      </cfif>
    </cfif>

    <cfif NOT handedOff>
      <cfquery datasource="hermes">
        UPDATE mail_import_runs
           SET ended_at = NOW(),
               exit_code = <cfqueryparam value="#Val(result.exit)#" cfsqltype="cf_sql_integer">,
               messages_before = <cfqueryparam value="#result.before#" cfsqltype="cf_sql_bigint" null="#NOT IsNumeric(result.before)#">,
               messages_after = <cfqueryparam value="#result.after#" cfsqltype="cf_sql_bigint" null="#NOT IsNumeric(result.after)#">,
               error_text = <cfqueryparam value="#runError#" cfsqltype="cf_sql_longvarchar" null="#NOT Len(runError)#">
         WHERE id = <cfqueryparam value="#openRuns.run_id#" cfsqltype="cf_sql_integer">
      </cfquery>
    </cfif>

    <cftry><cfif FileExists(statusPath)><cffile action="delete" file="#statusPath#"></cfif><cfcatch></cfcatch></cftry>
    <cftry><cfif FileExists(logPath)><cffile action="delete" file="#logPath#"></cfif><cfcatch></cfcatch></cftry>

    <cfif handedOff>
      <cfcontinue>
    </cfif>
  </cfif>

  <!--- ---- Close the job (either part) ---- --->
  <cfif Len(runError)>
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs
         SET status = 'failed', next_run_at = NULL,
             last_error = <cfqueryparam value="#runError#" cfsqltype="cf_sql_longvarchar">
       WHERE id = <cfqueryparam value="#openRuns.job_id#" cfsqltype="cf_sql_integer">
         AND status = 'running'
    </cfquery>
    <cfset miNotify(openRuns.username, openRuns.source_host, runError)>
  <cfelseif openRuns.mode EQ "repeat">
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs
         SET status = 'queued', last_error = NULL,
             next_run_at = DATE_ADD(NOW(), INTERVAL <cfqueryparam value="#openRuns.interval_minutes#" cfsqltype="cf_sql_integer"> MINUTE)
       WHERE id = <cfqueryparam value="#openRuns.job_id#" cfsqltype="cf_sql_integer">
         AND status = 'running'
    </cfquery>
  <cfelse>
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs
         SET status = 'finished', next_run_at = NULL, last_error = NULL, source_password = NULL, dav_password = NULL
       WHERE id = <cfqueryparam value="#openRuns.job_id#" cfsqltype="cf_sql_integer">
         AND status = 'running'
    </cfquery>
  </cfif>
</cfloop>

<!--- ================================================================
     2. START DUE JOBS
     ================================================================ --->
<cfquery name="runningNow" datasource="hermes">
  SELECT COUNT(*) AS total FROM mail_import_jobs WHERE status = 'running'
</cfquery>

<cfset slots = maxConcurrent - Val(runningNow.total)>
<cfif slots LTE 0>
  <cfoutput>Mail import: #runningNow.total# running, no free slots.</cfoutput>
  <cfabort>
</cfif>

<cfquery name="dueJobs" datasource="hermes">
  SELECT j.*, m.username, m.quota
  FROM mail_import_jobs j
  LEFT JOIN mailboxes m ON m.id = j.mailbox_id
  WHERE j.status = 'queued'
    AND j.next_run_at <= NOW()
  ORDER BY j.next_run_at, j.id
  LIMIT <cfqueryparam value="#slots#" cfsqltype="cf_sql_integer">
</cfquery>

<cfloop query="dueJobs">
  <cfset startError = "">
  <cfset token = LCase(Replace(CreateUUID(), "-", "", "all"))>
  <cfset inPath = "/opt/hermes/tmp/" & token & "_mi.in">
  <cfset shPath = "/opt/hermes/tmp/" & token & "_mi.sh">
  <cfset startOut = "">

  <cftry>
    <cfif NOT Len(dueJobs.username)>
      <cfthrow message="The target mailbox no longer exists.">
    </cfif>
    <cfif NOT Len(dueJobs.source_password)>
      <cfthrow message="The source password is no longer stored. Delete this job and add it again.">
    </cfif>

    <cfset sourcePass = decrypt(Trim(dueJobs.source_password), hermesKey, "AES", "Base64")>

    <cfset lines = []>
    <cfset ArrayAppend(lines, "HOST=" & dueJobs.source_host)>
    <cfset ArrayAppend(lines, "PORT=" & dueJobs.source_port)>
    <cfset ArrayAppend(lines, "SSL=" & dueJobs.source_ssl)>
    <cfset ArrayAppend(lines, "VERIFY=" & (Val(dueJobs.verify_cert) EQ 1 ? "yes" : "no"))>
    <cfset ArrayAppend(lines, "TARGET=" & dueJobs.username)>
    <cfset ArrayAppend(lines, "QUOTA=" & (REFind("^[0-9]+$", dueJobs.quota) ? dueJobs.quota : 0))>
    <cfset ArrayAppend(lines, "FEATURES=" & dueJobs.imapc_features)>
    <cfset ArrayAppend(lines, "PREFIX=" & dueJobs.folder_prefix)>
    <cfset ArrayAppend(lines, "SINCE_DAYS=" & Val(dueJobs.since_days))>
    <cfset ArrayAppend(lines, "MAX_MB=" & Val(dueJobs.max_message_mb))>
    <cfset ArrayAppend(lines, "TIMEOUT=" & Val(dueJobs.io_timeout))>
    <!--- Keys the runner's per-job incremental state (what was already imported). --->
    <cfset ArrayAppend(lines, "JOB=" & Val(dueJobs.id))>
    <!--- Dovecot 2.4 expands %{...} in these two values. Only "%{" is special:
         "%%{" gives a literal "%{", and any other % is passed through as is.
         So escape "%{" alone; doubling every % sent a wrong password whenever
         it contained one. Tested against 2.4.5. --->
    <cfset ArrayAppend(lines, "USER=" & Replace(dueJobs.source_username, "%{", "%%{", "all"))>
    <cfset ArrayAppend(lines, "PASS=" & Replace(sourcePass, "%{", "%%{", "all"))>
    <cfloop list="#dueJobs.exclude_folders#" delimiters="#Chr(10)##Chr(13)#" index="excludeFolder">
      <cfif Len(Trim(excludeFolder))>
        <cfset ArrayAppend(lines, "EXCLUDE=" & Trim(excludeFolder))>
      </cfif>
    </cfloop>

    <cfquery datasource="hermes">
      INSERT INTO mail_import_runs (job_id, token, started_at)
      VALUES (
        <cfqueryparam value="#dueJobs.id#" cfsqltype="cf_sql_integer">,
        <cfqueryparam value="#token#" cfsqltype="cf_sql_char">,
        NOW()
      )
    </cfquery>
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs SET status = 'running', last_error = NULL
       WHERE id = <cfqueryparam value="#dueJobs.id#" cfsqltype="cf_sql_integer">
    </cfquery>

    <cffile action="write" file="#inPath#" output="#ArrayToList(lines, Chr(10))#" charset="utf-8" mode="600" addNewLine="yes">
    <cffile action="write" file="#shPath#" output="/usr/local/bin/docker exec -i hermes_dovecot /bin/bash /scripts/mail_import_run.sh start #token# < #inPath#" charset="utf-8" mode="700">
    <cfexecute name="/bin/bash" arguments="#shPath#" variable="startOut" timeout="60"></cfexecute>

    <cfif NOT Find("started", startOut)>
      <cfthrow message="The import runner did not start: #Left(startOut, 500)#">
    </cfif>

    <cfcatch>
      <cfset startError = cfcatch.message>
    </cfcatch>
  </cftry>

  <!--- The file holding the password goes first and unconditionally. --->
  <cftry><cfif FileExists(inPath)><cffile action="delete" file="#inPath#"></cfif><cfcatch></cfcatch></cftry>
  <cftry><cfif FileExists(shPath)><cffile action="delete" file="#shPath#"></cfif><cfcatch></cfcatch></cftry>
  <cfset sourcePass = "">

  <cfif Len(startError)>
    <cfquery datasource="hermes">
      UPDATE mail_import_runs
         SET ended_at = NOW(), exit_code = -1,
             error_text = <cfqueryparam value="#startError#" cfsqltype="cf_sql_longvarchar">
       WHERE token = <cfqueryparam value="#token#" cfsqltype="cf_sql_char">
    </cfquery>
    <cfquery datasource="hermes">
      UPDATE mail_import_jobs
         SET status = 'failed', next_run_at = NULL,
             last_error = <cfqueryparam value="#startError#" cfsqltype="cf_sql_longvarchar">
       WHERE id = <cfqueryparam value="#dueJobs.id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfset miNotify(dueJobs.username, dueJobs.source_host, startError)>
  </cfif>
</cfloop>

<cfoutput>Mail import: #dueJobs.recordcount# job(s) considered.</cfoutput>
