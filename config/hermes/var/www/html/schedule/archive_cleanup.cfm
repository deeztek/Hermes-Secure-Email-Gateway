<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
MAIL ARCHIVE CLEANUP. Ofelia job hermes-archive-cleanup, hourly.

Every message is archived, clean mail included, so the archive disk fills at the
rate mail arrives. When it reaches the start level this deletes the oldest mail,
files and Message History rows, until the disk is down to the target level.
Mail newer than the minimum age is never deleted: if that is not enough, the
administrator is told instead, at most once a day.

Order matters: rows first, then files. A run that is cut short leaves the disk
above the start level and the oldest files in place, so the next run picks the
same mail again and finishes the job. The other way round would leave rows for
files that no longer exist.

Settings: System > System Settings > Mail Archive Cleanup.
Each run that deletes or fails is recorded in archive_cleanup_log.
--->
<cfsetting requesttimeout="21600">

<cffunction name="runArchiveScript" returntype="struct" output="false">
    <cfargument name="scriptArgs" type="string" required="true">
    <cfargument name="seconds" type="numeric" required="true">
    <cfset var out = "">
    <cfset var line = "">
    <cfset var res = {}>
    <cfexecute name="/opt/hermes/scripts/archive_cleanup.sh" arguments="#arguments.scriptArgs#" variable="out" timeout="#arguments.seconds#" />
    <cfloop list="#out#" index="line" delimiters="#chr(10)##chr(13)#">
        <cfset res[ListFirst(line, "=")] = Trim(ListRest(line, "="))>
    </cfloop>
    <cfif StructKeyExists(res, "error")>
        <cfthrow message="#res.error#">
    </cfif>
    <cfif NOT StructKeyExists(res, "usage") OR NOT REFind("^[0-9]{1,3}$", res.usage)>
        <cfthrow message="the disk check gave no result">
    </cfif>
    <cfreturn res>
</cffunction>

<cftry>
<cflock name="hermes_archive_cleanup" type="exclusive" timeout="2" throwontimeout="true">

    <cfinclude template="/admin/2/inc/get_archive_cleanup_settings.cfm">
    <cfset acStatus = "">
    <cfset acDetail = "">
    <cfset acMessages = 0>
    <cfset acFiles = 0>
    <cfset acBytes = 0>
    <cfset acBefore = 0>
    <cfset acAfter = 0>

    <cftry>
        <cfset acDisk = runArchiveScript("usage", 60)>
        <cfset acBefore = acDisk.usage>
        <cfset acAfter = acBefore>

        <cfif acBefore GTE archiveStart>
            <cfset acPlan = runArchiveScript("plan #archiveTarget# #archiveMinDays#", 7200)>
            <cfif NOT REFind("^[0-9]{1,12}$", acPlan.cutoff)>
                <cfthrow message="the cleanup plan gave no cutoff">
            </cfif>

            <cfif acPlan.cutoff GT 0>
                <!--- Same rows in both statements: new mail never gets an older time_num. --->
                <cfloop condition="true">
                    <cftransaction>
                        <cfquery datasource="hermes">
                        DELETE r FROM msgrcpt r JOIN (
                            SELECT mail_id FROM msgs WHERE time_num < <cfqueryparam cfsqltype="cf_sql_bigint" value="#acPlan.cutoff#">
                            ORDER BY time_num, partition_tag, mail_id LIMIT 2000
                        ) t ON r.mail_id = t.mail_id
                        </cfquery>
                        <cfquery datasource="hermes" result="acDeleted">
                        DELETE FROM msgs WHERE time_num < <cfqueryparam cfsqltype="cf_sql_bigint" value="#acPlan.cutoff#">
                        ORDER BY time_num, partition_tag, mail_id LIMIT 2000
                        </cfquery>
                    </cftransaction>
                    <cfset acMessages += acDeleted.recordCount>
                    <cfif acDeleted.recordCount LT 2000><cfbreak></cfif>
                </cfloop>

                <cfset acDone = runArchiveScript("delete #acPlan.cutoff#", 10800)>
                <cfset acFiles = acDone.files>
                <cfset acBytes = acPlan.bytes>
                <cfset acAfter = acDone.usage>
            </cfif>

            <!--- Short of the target but back under the start level is no problem yet. --->
            <cfif acPlan.enough EQ 1 OR acAfter LT archiveStart>
                <cfset acStatus = "ok">
            <cfelse>
                <cfset acStatus = "limit">
                <cfset acDetail = "All archived mail older than #archiveMinDays# days is already deleted, and newer mail is never deleted.">
            </cfif>
        </cfif>

        <cfcatch type="any">
            <cfset acStatus = "error">
            <cfset acDetail = Left(cfcatch.message, 500)>
        </cfcatch>
    </cftry>

    <cfif acStatus IS "">
        <cfoutput>ARCHIVE_CLEANUP_OK nothing to do: #acBefore#% used, starts at #archiveStart#%</cfoutput>
    <cfelse>
        <!--- Tell the administrator about a problem, at most once a day. --->
        <cfset acNotify = 0>
        <cfif acStatus IS NOT "ok">
            <cfquery name="acRecent" datasource="hermes">
            SELECT COUNT(*) AS n FROM archive_cleanup_log WHERE notified = 1 AND run_at > DATE_SUB(NOW(), INTERVAL 1 DAY)
            </cfquery>
            <cfif acRecent.n EQ 0><cfset acNotify = 1></cfif>
        </cfif>

        <!--- A problem that repeats every hour is recorded once a day, unless mail was deleted. --->
        <cfif acStatus IS "ok" OR acNotify OR acMessages GT 0 OR acFiles GT 0>
            <cfquery name="acOldest" datasource="hermes">
            SELECT MIN(time_num) AS t FROM msgs
            </cfquery>
            <cfquery datasource="hermes">
            INSERT INTO archive_cleanup_log (run_at, status, usage_before, usage_after, messages, files, bytes, oldest_kept, notified, detail)
            VALUES (NOW(), <cfqueryparam cfsqltype="cf_sql_varchar" value="#acStatus#">,
                <cfqueryparam cfsqltype="cf_sql_integer" value="#acBefore#">, <cfqueryparam cfsqltype="cf_sql_integer" value="#acAfter#">,
                <cfqueryparam cfsqltype="cf_sql_bigint" value="#acMessages#">, <cfqueryparam cfsqltype="cf_sql_bigint" value="#acFiles#">,
                <cfqueryparam cfsqltype="cf_sql_bigint" value="#acBytes#">,
                <cfif Len(acOldest.t)>FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_bigint" value="#acOldest.t#">)<cfelse>NULL</cfif>,
                <cfqueryparam cfsqltype="cf_sql_integer" value="#acNotify#">,
                <cfqueryparam cfsqltype="cf_sql_varchar" value="#acDetail#">)
            </cfquery>
        </cfif>

        <cfoutput>ARCHIVE_CLEANUP_#UCase(acStatus)# #acBefore#% to #acAfter#%, #acMessages# messages, #acFiles# files, #NumberFormat(acBytes / 1073741824, "0.0")# GB #EncodeForHTML(acDetail)#</cfoutput>

        <cfif acNotify>
            <cfquery name="acMailSettings" datasource="hermes">
            SELECT parameter, value FROM system_settings
            WHERE parameter IN ('postmaster', 'admin_email', 'pushover_enabled', 'pushover_api_token', 'pushover_user_key')
            </cfquery>
            <cfset acMail = {postmaster: "", admin_email: "", pushover_enabled: "", pushover_api_token: "", pushover_user_key: ""}>
            <cfloop query="acMailSettings"><cfset acMail[acMailSettings.parameter] = Trim(acMailSettings.value)></cfloop>
            <cfif acStatus IS "limit">
                <cfset acSubject = "Mail Archive Disk #acAfter#% Full">
                <cfset acText = "The mail archive disk is #acAfter#% full and the automatic cleanup could not bring it below #archiveStart#%. #acDetail#">
            <cfelse>
                <cfset acSubject = "Mail Archive Cleanup Failed">
                <cfset acText = "The automatic cleanup of the mail archive failed, so the archive disk can fill up. The error was: #acDetail#">
            </cfif>

            <cfif ListFindNoCase("1,true", acMail.pushover_enabled) AND Len(acMail.pushover_api_token) AND Len(acMail.pushover_user_key)>
                <cftry>
                    <cfhttp url="https://api.pushover.net/1/messages.json" method="POST" timeout="20">
                        <cfhttpparam type="formfield" name="token" value="#acMail.pushover_api_token#">
                        <cfhttpparam type="formfield" name="user" value="#acMail.pushover_user_key#">
                        <cfhttpparam type="formfield" name="title" value="Hermes SEG: #acSubject#">
                        <cfhttpparam type="formfield" name="message" value="#acText#">
                        <cfhttpparam type="formfield" name="priority" value="1">
                    </cfhttp>
                <cfcatch type="any"><!--- e-mail still goes out ---></cfcatch>
                </cftry>
            </cfif>

            <cfmail from="#acMail.postmaster#" to="#acMail.admin_email#" server="hermes_postfix_dkim" port="10026" type="html"
                subject="[Hermes SEG] Warning Notification: #acSubject#">
                <div align="center">
                    <b>*** Please do not reply to this e-mail. This mailbox is not monitored ***</b><br><br>
                    <h2>Hermes SEG Warning Notification</h2>
                    #EncodeForHTML(acText)#<br><br>
                    Mail is deferred when this disk is full.
                    <cfif acStatus IS "limit">Add space to the archive disk, remove other data from it, or lower the minimum age under System --> System Settings --> Mail Archive Cleanup.</cfif><br><br>
                </div>
            </cfmail>
        </cfif>
    </cfif>
</cflock>
<cfcatch type="lock">
    <cfoutput>ARCHIVE_CLEANUP_BUSY another run is still working</cfoutput>
</cfcatch>
</cftry>
