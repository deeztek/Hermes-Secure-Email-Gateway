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

<!---
MAIL IMPORT: TEST CONNECTION (AJAX endpoint, #418)

Called by the Test Connection button of the Add / Edit Import form, with the
whole form. Validates it exactly as Save does (mail_import_validate.cfm), then
logs in to the source without copying anything:

  - mail:      mail_import_run.sh test in hermes_dovecot (the same imapc
               login and folder listing a real run starts with)
  - calendars: dav_import_run.sh test in hermes_nextcloud (login, discovery,
               and a check that the Nextcloud account exists)

Both run at once, each capped at 45 seconds inside its container. Passwords
travel the same way as for a real run: stdin, through mode 600 files deleted
straight after. On an edit, a blank password field uses the stored one.

Output: application/json
  { "error": "", "imap": {"state": "ok|warn|fail", "text": ""},
    "dav": {"state": "ok|fail|none", "text": "",
            "collections": [{"kind", "key", "name", "default", "on"}, ...]} }
Texts are plain text; the page inserts them with .text().
--->

<cfsetting requesttimeout="120" showdebugoutput="false">
<cfcontent type="application/json" reset="true">

<cfset res = {"error": "", "imap": {"state": "fail", "text": ""}, "dav": {"state": "none", "text": "", "collections": []}}>
<cfset reqHeaders = getHttpRequestData().headers>

<!--- POST from the page's own script only. A cross-site form cannot set this
     header, and it never reaches the runners. --->
<cfif cgi.request_method NEQ "POST" OR NOT StructKeyExists(reqHeaders, "X-Requested-With")
      OR reqHeaders["X-Requested-With"] NEQ "XMLHttpRequest">
  <cfset res.error = "Invalid request.">
  <cfoutput>#SerializeJSON(res)#</cfoutput>
  <cfabort>
</cfif>

<cfset action = (StructKeyExists(form, "action") AND form.action EQ "edit_import") ? "edit_import" : "add_import">
<cfinclude template="mail_import_messages.cfm">
<cfinclude template="mail_import_validate.cfm">
<cfif miErr NEQ 0>
  <cfset res.error = StructKeyExists(miErrors, miErr) ? miErrors[miErr] : "Check the form.">
  <cfoutput>#SerializeJSON(res)#</cfoutput>
  <cfabort>
</cfif>

<cfset tmpDir = "/opt/hermes/tmp">
<cfset davStateDir = "/opt/hermes/tmp/dav_import">
<cfset imapToken = LCase(Replace(CreateUUID(), "-", "", "all"))>
<cfset davToken = LCase(Replace(CreateUUID(), "-", "", "all"))>
<cfset files = {
  "imapIn": tmpDir & "/" & imapToken & "_mitest.in",
  "imapOut": tmpDir & "/" & imapToken & "_mitest.out",
  "davIn": tmpDir & "/" & davToken & "_davtest.in",
  "davOut": tmpDir & "/" & davToken & "_davtest.out",
  "sh": tmpDir & "/" & imapToken & "_mitest.sh"
}>
<cfset imapResult = {"exit": "", "folders": "0", "messages": "0", "failed": "", "reason": ""}>
<cfset davResult = {"exit": "", "reason": "", "calendars": "0", "addressbooks": "0", "collections": "[]"}>
<cfset imapRaw = "">
<cfset davRaw = "">
<cfset srcPass = "">
<cfset davPass = "">

<!--- key=value lines into the keys already in `into`. --->
<cffunction name="miParse" returntype="void" output="false">
  <cfargument name="raw" type="string" required="true">
  <cfargument name="into" type="struct" required="true">
  <cfset var line = "">
  <cfset var key = "">
  <cfloop list="#arguments.raw#" delimiters="#Chr(10)##Chr(13)#" index="line">
    <cfset key = ListFirst(line, "=")>
    <cfif StructKeyExists(arguments.into, key)>
      <cfset arguments.into[key] = ListLen(line, "=") GT 1 ? ListRest(line, "=") : "">
    </cfif>
  </cfloop>
</cffunction>

<cftry>
  <cffile action="read" file="/opt/hermes/keys/hermes.key" variable="hermesKey" charset="utf-8">
  <cfif Len(thePass)>
    <cfset srcPass = thePass>
  <cfelse>
    <cfset srcPass = decrypt(Trim(editJob.source_password), hermesKey, "AES", "Base64")>
  </cfif>

  <!--- Mail: the same job lines schedule/mail_import.cfm sends. Dovecot 2.4
       expands %{...} in the login values, so "%{" is escaped there too. --->
  <cfset lines = []>
  <cfset ArrayAppend(lines, "HOST=" & theHost)>
  <cfset ArrayAppend(lines, "PORT=" & Val(thePort))>
  <cfset ArrayAppend(lines, "SSL=" & theSsl)>
  <cfset ArrayAppend(lines, "VERIFY=" & (theVerify EQ 1 ? "yes" : "no"))>
  <cfset ArrayAppend(lines, "TARGET=" & checkMailbox.username)>
  <cfset ArrayAppend(lines, "QUOTA=" & (REFind("^[0-9]+$", checkMailbox.quota) ? checkMailbox.quota : 0))>
  <cfset ArrayAppend(lines, "FEATURES=" & cleanFeatures)>
  <cfset ArrayAppend(lines, "PREFIX=" & thePrefix)>
  <cfset ArrayAppend(lines, "JOB=0")>
  <cfset ArrayAppend(lines, "USER=" & Replace(theUser, "%{", "%%{", "all"))>
  <cfset ArrayAppend(lines, "PASS=" & Replace(srcPass, "%{", "%%{", "all"))>
  <cffile action="write" file="#files.imapIn#" output="#ArrayToList(lines, Chr(10))#" charset="utf-8" mode="600" addNewLine="yes">

  <cfset script = "umask 077" & Chr(10)
      & "/usr/local/bin/docker exec -i hermes_dovecot /bin/bash /scripts/mail_import_run.sh test " & imapToken
      & " < " & files.imapIn & " > " & files.imapOut & " 2>&1 &" & Chr(10)>

  <cfif theDav EQ 1>
    <cfif Len(theDavUser)>
      <cfset davUser = theDavUser>
      <cfif Len(theDavPass)>
        <cfset davPass = theDavPass>
      <cfelse>
        <cfset davPass = decrypt(Trim(editJob.dav_password), hermesKey, "AES", "Base64")>
      </cfif>
    <cfelse>
      <cfset davUser = theUser>
      <cfset davPass = srcPass>
    </cfif>
    <cfset lines = []>
    <cfset ArrayAppend(lines, "CALDAV=" & theDavUrl)>
    <cfset ArrayAppend(lines, "CARDDAV=" & theCardUrl)>
    <cfset ArrayAppend(lines, "VERIFY=" & (theVerify EQ 1 ? "yes" : "no"))>
    <cfset ArrayAppend(lines, "TARGET=" & checkMailbox.username)>
    <cfset ArrayAppend(lines, "USER=" & davUser)>
    <cfset ArrayAppend(lines, "PASS=" & davPass)>
    <cfloop list="#theDavSelection#" delimiters="#Chr(10)#" index="selLine">
      <cfset ArrayAppend(lines, "SELECT=" & selLine)>
    </cfloop>
    <cffile action="write" file="#files.davIn#" output="#ArrayToList(lines, Chr(10))#" charset="utf-8" mode="600" addNewLine="yes">
    <cfset script = script
        & "( /usr/local/bin/docker exec hermes_nextcloud sh -c 'mkdir -p " & davStateDir & " && chown www-data:www-data " & davStateDir & " && chmod 755 " & davStateDir & "' > /dev/null 2>&1 ; "
        & "/usr/local/bin/docker exec -i -u www-data hermes_nextcloud /bin/bash /opt/hermes/scripts/dav_import_run.sh test " & davToken
        & " < " & files.davIn & " > " & files.davOut & " 2>&1 ) &" & Chr(10)>
  </cfif>
  <cfset script = script & "wait" & Chr(10)>

  <cffile action="write" file="#files.sh#" output="#script#" charset="utf-8" mode="700">
  <cfexecute name="/bin/bash" arguments="#files.sh#" variable="shOut" timeout="100"></cfexecute>

  <cfif FileExists(files.imapOut)>
    <cffile action="read" file="#files.imapOut#" variable="imapRaw" charset="utf-8">
  </cfif>
  <cfif theDav EQ 1 AND FileExists(files.davOut)>
    <cffile action="read" file="#files.davOut#" variable="davRaw" charset="utf-8">
  </cfif>
  <cfcatch>
    <cfset res.error = "The test could not run: " & cfcatch.message>
  </cfcatch>
</cftry>

<!--- The files holding passwords go first and unconditionally. --->
<cfloop collection="#files#" item="fileKey">
  <cftry><cfif FileExists(files[fileKey])><cffile action="delete" file="#files[fileKey]#"></cfif><cfcatch></cfcatch></cftry>
</cfloop>
<cfset srcPass = "">
<cfset davPass = "">

<cfif NOT Len(res.error)>
  <!--- Mail --->
  <cfset miParse(imapRaw, imapResult)>
  <cfif imapResult.exit EQ "0">
    <cfset res.imap.state = "ok">
    <cfset res.imap.text = "Logged in. " & Val(imapResult.folders) & " folders, "
        & Val(imapResult.messages) & " messages.">
    <!--- Folders the source server would not report on (it stalled or
         refused). The rest of the account is fine; the import allows each
         command the Timeout setting (600 s by default) instead of 30 s. --->
    <cfif Len(imapResult.failed)>
      <cfset res.imap.state = "warn">
      <cfset res.imap.text = res.imap.text & " The source server did not answer for: " & imapResult.failed
          & ". The import waits longer, but if it fails on these folders, add them to Exclude Folders.">
    </cfif>
  <cfelseif imapResult.exit EQ "2">
    <cfset res.imap.text = "The source server refused the login: " & imapResult.reason>
  <cfelseif Len(imapResult.exit)>
    <cfset res.imap.text = imapResult.reason>
  <cfelse>
    <cfset res.imap.text = "No answer from the mail test. " & Left(Trim(imapRaw), 300)>
  </cfif>

  <!--- Calendars and contacts --->
  <cfif theDav EQ 1>
    <cfset miParse(davRaw, davResult)>
    <cfif davResult.exit EQ "0">
      <cfset res.dav.state = "ok">
      <cfset res.dav.text = "Logged in. Found " & Val(davResult.calendars) & " calendar(s) and "
          & Val(davResult.addressbooks) & " address book(s). Untick any you do not want imported, then save.">
      <!--- Rebuilt with quoted keys so the JSON keeps lower case, and only
           the fields the form needs. --->
      <cftry>
        <cfset found = DeserializeJSON(davResult.collections)>
        <cfloop array="#found#" index="one">
          <cfif IsStruct(one) AND StructKeyExists(one, "key") AND StructKeyExists(one, "name")
                AND StructKeyExists(one, "default") AND StructKeyExists(one, "on")
                AND REFind("^/[A-Za-z0-9._~%/-]{0,500}$", one["key"])>
            <cfset ArrayAppend(res.dav.collections, {
                "kind": (StructKeyExists(one, "kind") AND one["kind"] EQ "calendar" ? "calendar" : "addressbook"),
                "key": one["key"],
                "name": Left(one["name"], 200),
                "default": (IsBoolean(one["default"]) AND one["default"] ? true : false),
                "on": (IsBoolean(one["on"]) AND one["on"] ? true : false)})>
          </cfif>
        </cfloop>
        <cfcatch></cfcatch>
      </cftry>
    <cfelseif Len(davResult.exit)>
      <cfset res.dav.state = "fail">
      <cfset res.dav.text = davResult.reason>
    <cfelse>
      <cfset res.dav.state = "fail">
      <cfset res.dav.text = "No answer from the calendar and contact test. It stops after 45 seconds, so the DAV server may be slow or unreachable. " & Left(Trim(davRaw), 300)>
    </cfif>
  </cfif>
</cfif>

<cfoutput>#SerializeJSON(res)#</cfoutput>
<cfabort>
