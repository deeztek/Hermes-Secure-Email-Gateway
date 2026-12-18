<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
DISK SPACE HEALTH CHECK. Ofelia job hermes-health-check-disk, every 15 minutes.

Measures the five storage areas (system disk, Data, Archive, Vmail, Nextcloud)
and warns the administrator when a disk reaches the threshold set under
System > System Notifications. Areas that share one disk are reported once.
Mail is deferred when the disk holding the queue or the database is full, so
this check always e-mails; Pushover is added when it is set up and the Disk
Space Health Check notification is switched on.

A disk is reported again after 24 hours, or sooner if it has grown 5 points
since the last warning. At 95% or more (or the disk's own warning level, if
that is higher) it is reported on every run, like the mail queue check: mail
is about to be deferred. Once it is back under the threshold the next crossing
is reported straight away. State is kept in disk_space_alerts.

The disk holding the mail archive is kept between the Mail Archive Cleanup
levels by that cleanup, which warns on its own when it cannot keep up. For that
disk this check warns only above the cleanup's start level plus 2, so a normal
climb to the start level between two hourly cleanups does not raise an alarm.
--->
<cfsetting requesttimeout="120" enablecfoutputonly="true">
<cfcontent type="text/plain">

<cftry>
<cflock name="hermes_health_check_disk" type="exclusive" timeout="2" throwontimeout="true">

    <cfinclude template="/admin/2/inc/get_health_check_settings.cfm">
    <cfinclude template="/admin/2/inc/get_archive_cleanup_settings.cfm">

    <cfset dcLabels = {system: "System disk", data: "Data", archive: "Archive", vmail: "Mailboxes (Vmail)", nextcloud: "Nextcloud"}>
    <cfset dcDisks = StructNew("ordered")>
    <cfset dcError = "">

    <cftry>
        <cfset dcOut = "">
        <cfexecute name="/opt/hermes/scripts/disk_space_check.sh" variable="dcOut" timeout="60" />
        <cfloop list="#dcOut#" index="dcLine" delimiters="#chr(10)##chr(13)#">
            <cfif Left(dcLine, 6) IS "error=">
                <cfthrow message="#Mid(dcLine, 7, 400)#">
            </cfif>
            <cfset dcParts = ListToArray(dcLine, "|", true)>
            <cfif ArrayLen(dcParts) NEQ 5 OR NOT StructKeyExists(dcLabels, dcParts[1])
                  OR NOT REFind("^[0-9]{1,3}$", dcParts[3]) OR NOT REFind("^[0-9]{1,15}$", dcParts[4]) OR NOT REFind("^[0-9]{1,15}$", dcParts[5])>
                <cfcontinue>
            </cfif>
            <cfset dcFs = Left(dcParts[2], 255)>
            <cfif NOT StructKeyExists(dcDisks, dcFs)>
                <cfset dcDisks[dcFs] = {areas: [], usage: Int(dcParts[3]), sizeKb: dcParts[4], availKb: dcParts[5]}>
            </cfif>
            <cfset ArrayAppend(dcDisks[dcFs].areas, dcParts[1])>
        </cfloop>
        <cfif StructIsEmpty(dcDisks)>
            <cfthrow message="the disk check gave no result">
        </cfif>
        <cfcatch type="any">
            <cfset dcError = Left(cfcatch.message, 400)>
        </cfcatch>
    </cftry>

    <cfquery name="dcState" datasource="hermes">
    SELECT disk, last_usage, (last_alert < DATE_SUB(NOW(), INTERVAL 1 DAY)) AS stale FROM disk_space_alerts
    </cfquery>
    <cfset dcPrev = {}>
    <cfloop query="dcState">
        <cfset dcPrev[dcState.disk] = {usage: dcState.last_usage, stale: dcState.stale}>
    </cfloop>

    <cfset dcSend = false>
    <cfset dcFull = []>

    <cfif Len(dcError)>
        <!--- A failed check is reported once a day. --->
        <cfif NOT StructKeyExists(dcPrev, "-error-") OR dcPrev["-error-"].stale>
            <cfset dcSend = true>
            <cfquery datasource="hermes">
            REPLACE INTO disk_space_alerts (disk, areas, last_alert, last_usage) VALUES ('-error-', '', NOW(), 0)
            </cfquery>
        </cfif>
    <cfelse>
        <cfloop collection="#dcDisks#" item="dcFs">
            <cfset dcDisk = dcDisks[dcFs]>
            <cfset dcDisk.limit = diskThreshold>
            <cfif ArrayFind(dcDisk.areas, "archive")>
                <cfset dcDisk.limit = Min(99, Max(diskThreshold, archiveStart + 2))>
            </cfif>
            <cfset dcNames = []>
            <cfloop array="#dcDisk.areas#" index="dcArea"><cfset ArrayAppend(dcNames, dcLabels[dcArea])></cfloop>
            <cfset dcDisk.names = ArrayToList(dcNames, ", ")>

            <cfif dcDisk.usage GTE dcDisk.limit>
                <cfset ArrayAppend(dcFull, dcDisk)>
                <cfif dcDisk.usage GTE Max(95, dcDisk.limit) OR NOT StructKeyExists(dcPrev, dcFs) OR dcPrev[dcFs].stale
                      OR dcDisk.usage GTE dcPrev[dcFs].usage + 5>
                    <cfset dcSend = true>
                </cfif>
            </cfif>
        </cfloop>

        <!--- Forget disks that are fine again or gone, so the next crossing is reported at once. --->
        <cfloop collection="#dcPrev#" item="dcFs">
            <cfif NOT StructKeyExists(dcDisks, dcFs) OR dcDisks[dcFs].usage LT dcDisks[dcFs].limit>
                <cfquery datasource="hermes">
                DELETE FROM disk_space_alerts WHERE disk = <cfqueryparam cfsqltype="cf_sql_varchar" value="#dcFs#">
                </cfquery>
            </cfif>
        </cfloop>

        <!--- Every disk in the warning is marked as reported. --->
        <cfif dcSend>
            <cfloop collection="#dcDisks#" item="dcFs">
                <cfif dcDisks[dcFs].usage GTE dcDisks[dcFs].limit>
                    <cfquery datasource="hermes">
                    REPLACE INTO disk_space_alerts (disk, areas, last_alert, last_usage)
                    VALUES (<cfqueryparam cfsqltype="cf_sql_varchar" value="#dcFs#">,
                            <cfqueryparam cfsqltype="cf_sql_varchar" value="#Left(dcDisks[dcFs].names, 255)#">,
                            NOW(), <cfqueryparam cfsqltype="cf_sql_integer" value="#dcDisks[dcFs].usage#">)
                    </cfquery>
                </cfif>
            </cfloop>
        </cfif>
    </cfif>

    <!--- Result line for the Ofelia log. --->
    <cfif Len(dcError)>
        <cfoutput>DISK_CHECK_ERROR #dcError#</cfoutput>
    <cfelse>
        <cfset dcSummary = []>
        <cfloop collection="#dcDisks#" item="dcFs">
            <cfset ArrayAppend(dcSummary, "#dcDisks[dcFs].names# #dcDisks[dcFs].usage#% (warns at #dcDisks[dcFs].limit#%)")>
        </cfloop>
        <cfoutput>DISK_CHECK_<cfif ArrayLen(dcFull)>FULL<cfelse>OK</cfif> #ArrayToList(dcSummary, "; ")#<cfif dcSend> warning sent</cfif></cfoutput>
    </cfif>

    <cfif dcSend>
        <cfquery name="dcMailSettings" datasource="hermes">
        SELECT parameter, value FROM system_settings
        WHERE parameter IN ('postmaster', 'admin_email', 'pushover_enabled', 'pushover_api_token', 'pushover_user_key')
        </cfquery>
        <cfset dcMail = {postmaster: "", admin_email: "", pushover_enabled: "", pushover_api_token: "", pushover_user_key: ""}>
        <cfloop query="dcMailSettings"><cfset dcMail[dcMailSettings.parameter] = Trim(dcMailSettings.value)></cfloop>
        <cfquery name="dcNotif" datasource="hermes">
        SELECT enabled FROM pushover_notifications WHERE name = 'disk_space_check'
        </cfquery>
        <cfquery name="dcConsole" datasource="hermes">
        SELECT value2 FROM parameters2 WHERE parameter = 'console.host' AND module = 'console'
        </cfquery>

        <cfif Len(dcError)>
            <cfset dcSubject = "Disk Space Check Failed">
            <cfset dcLines = ["The disk space check could not measure the disks, so a full disk would not be reported. The error was: #dcError#"]>
        <cfelse>
            <cfset dcSubject = "Disk Space Low">
            <cfset dcLines = []>
            <cfloop array="#dcFull#" index="dcDisk">
                <cfset ArrayAppend(dcLines, "#dcDisk.names#: #dcDisk.usage#% full, #NumberFormat(dcDisk.availKb / 1048576, '0.0')# GB free of #NumberFormat(dcDisk.sizeKb / 1048576, '0.0')# GB (warns at #dcDisk.limit#%)")>
            </cfloop>
        </cfif>

        <cfif ListFindNoCase("1,true", dcMail.pushover_enabled) AND Len(dcMail.pushover_api_token) AND Len(dcMail.pushover_user_key)
              AND dcNotif.recordCount AND dcNotif.enabled EQ 1>
            <cftry>
                <cfhttp url="https://api.pushover.net/1/messages.json" method="POST" timeout="20">
                    <cfhttpparam type="formfield" name="token" value="#dcMail.pushover_api_token#">
                    <cfhttpparam type="formfield" name="user" value="#dcMail.pushover_user_key#">
                    <cfhttpparam type="formfield" name="title" value="Hermes SEG: #dcSubject#">
                    <cfhttpparam type="formfield" name="message" value="#Left(ArrayToList(dcLines, chr(10)), 1000)#">
                    <cfif Len(dcConsole.value2)>
                        <cfhttpparam type="formfield" name="url" value="https://#dcConsole.value2#/admin/2/">
                        <cfhttpparam type="formfield" name="url_title" value="Open Admin Console">
                    </cfif>
                    <cfhttpparam type="formfield" name="priority" value="1">
                </cfhttp>
            <cfcatch type="any"><!--- e-mail still goes out ---></cfcatch>
            </cftry>
        </cfif>

        <cfif Len(dcMail.postmaster) AND Len(dcMail.admin_email)>
            <cfmail from="#dcMail.postmaster#" to="#dcMail.admin_email#" server="hermes_postfix_dkim" port="10026" type="html"
                subject="[Hermes SEG] Warning Notification: #dcSubject#">
                <div align="center">
                    <b>*** Please do not reply to this e-mail. This mailbox is not monitored ***</b><br><br>
                    <h2>Hermes SEG Warning Notification</h2>
                    <cfloop array="#dcLines#" index="dcLine">#EncodeForHTML(dcLine)#<br></cfloop><br>
                    <cfif NOT Len(dcError)>
                        Mail is deferred when the disk holding the mail queue or the database is full. Add space to the disk or remove data from it.
                        The dashboard shows the current usage of each storage area.<br><br>
                    </cfif>
                </div>
            </cfmail>
        </cfif>
    </cfif>
</cflock>
<cfcatch type="lock">
    <cfoutput>DISK_CHECK_BUSY another run is still working</cfoutput>
</cfcatch>
</cftry>
