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
MAIL IMPORT: CALENDAR OR CONTACTS FROM A FILE OR LINK (AJAX endpoint, #389)

Called by the Import Calendar or Contacts dialog on the Mail Import page.
Imports into the mailbox's Nextcloud account, while the administrator waits:

  - calendar_file : an uploaded .ics file
  - calendar_link : a published ICS link (http, https or webcal)
  - contacts_file : an uploaded .vcf file

into the default calendar / address book, or one with the name given
(created if missing). The work is done by `dav_import.php file` in
hermes_nextcloud, the same code Mail Import's calendar and contact copy uses
(#418): events and contacts already there are skipped, so a repeat import
creates nothing new. A link is fetched there with the same address checks
(not this server's containers, loopback or link-local).

The job travels on stdin (KEY=VALUE lines, a blank line, then the file);
nothing from the request is put on a command line. The upload is deleted
straight after.

Output: application/json { "error": "", "state": "ok|warn|fail", "text": "" }
Texts are plain text; the page inserts them with .text().
--->

<cfsetting requesttimeout="660" showdebugoutput="false">
<cfcontent type="application/json" reset="true">
<cfinclude template="unsafe_text_chars.cfm">

<cfset res = {"error": "", "state": "fail", "text": ""}>
<cfset maxBytes = 20 * 1024 * 1024>
<cfset reqHeaders = getHttpRequestData(false).headers>

<cfif cgi.request_method NEQ "POST" OR NOT StructKeyExists(reqHeaders, "X-Requested-With")
      OR reqHeaders["X-Requested-With"] NEQ "XMLHttpRequest">
  <cfset res.error = "Invalid request.">
  <cfcontent type="application/json" reset="true"><cfoutput>#SerializeJSON(res)#</cfoutput>
  <cfabort>
</cfif>

<cffunction name="ccFail" returntype="void" output="true">
  <cfargument name="msg" type="string" required="true">
  <cfset res.error = arguments.msg>
  <cfcontent type="application/json" reset="true"><cfoutput>#SerializeJSON(res)#</cfoutput>
  <cfabort>
</cffunction>

<cfset ccKind = StructKeyExists(form, "cc_kind") ? Trim(form.cc_kind) : "">
<cfset ccMailbox = StructKeyExists(form, "cc_mailbox_id") ? Trim(form.cc_mailbox_id) : "">
<cfset ccTarget = StructKeyExists(form, "cc_target") ? Trim(form.cc_target) : "default">
<cfset ccName = StructKeyExists(form, "cc_name") ? Trim(form.cc_name) : "">
<cfset ccUrl = StructKeyExists(form, "cc_url") ? Trim(form.cc_url) : "">

<cfif NOT ListFind("calendar_file,calendar_link,contacts_file", ccKind)>
  <cfset ccFail("Choose Calendar file, Calendar link or Contacts file.")>
</cfif>
<cfif NOT REFind("^[0-9]{1,10}$", ccMailbox)>
  <cfset ccFail("Choose a mailbox.")>
</cfif>
<cfif NOT ListFind("default,new", ccTarget)>
  <cfset ccFail("Choose where to import to.")>
</cfif>
<cfif ccTarget EQ "new">
  <cfif ccName EQ "" OR Len(ccName) GT 100>
    <cfset ccFail("Enter a name of 1 to 100 characters for the new calendar or address book.")>
  </cfif>
  <cfif REFind(unsafeTextRegex, ccName)>
    <cfset ccFail("The name cannot contain these characters: " & unsafeTextShown)>
  </cfif>
<cfelse>
  <cfset ccName = "">
</cfif>
<cfif ccKind EQ "calendar_link">
  <cfif REFindNoCase("^webcals?://", ccUrl)>
    <cfset ccUrl = REReplaceNoCase(ccUrl, "^webcals?://", "https://")>
  </cfif>
  <cfif Len(ccUrl) GT 2000 OR NOT REFindNoCase("^https?://[^\s""<>\\\x00-\x1F\x7F]+$", ccUrl)>
    <cfset ccFail("Enter the calendar link as an http, https or webcal address.")>
  </cfif>
</cfif>

<cfquery name="ccBox" datasource="hermes">
  SELECT id, username, nextcloud_enabled FROM mailboxes
  WHERE id = <cfqueryparam value="#ccMailbox#" cfsqltype="cf_sql_integer">
    AND active = 1
    AND mailbox_type = 'user'
</cfquery>
<cfif ccBox.recordcount NEQ 1>
  <cfset ccFail("The mailbox was not found or is not active.")>
</cfif>
<cfif Val(ccBox.nextcloud_enabled) NEQ 1>
  <cfset ccFail("Nextcloud is off for this mailbox. Turn it on in Mailboxes first.")>
</cfif>

<cfset ccToken = LCase(Replace(CreateUUID(), "-", "", "all"))>
<cfset ccDir = "/opt/hermes/tmp/" & ccToken & "_ccimport">
<cfset ccUpload = "">
<cfset ccRaw = "">

<cftry>
  <cfdirectory action="create" directory="#ccDir#" mode="700">

  <cfif ccKind NEQ "calendar_link">
    <cfif NOT StructKeyExists(form, "cc_file") OR NOT Len(form.cc_file)>
      <cfthrow type="ccUser" message="Choose a file to import.">
    </cfif>
    <cffile action="upload" fileField="cc_file" destination="#ccDir#" nameConflict="makeunique" mode="600">
    <cfset ccExt = LCase(cffile.clientFileExt)>
    <cfset ccSize = Val(cffile.fileSize)>
    <!--- A fixed name: the browser's file name never reaches the script. --->
    <cfset ccUpload = ccDir & "/upload.dat">
    <cffile action="rename" source="#ccDir#/#cffile.serverFile#" destination="#ccUpload#">
    <cfif ccKind EQ "calendar_file" AND NOT ListFind("ics,ical,ifb,icalendar", ccExt)>
      <cfthrow type="ccUser" message="Choose an iCalendar file (.ics).">
    </cfif>
    <cfif ccKind EQ "contacts_file" AND NOT ListFind("vcf,vcard", ccExt)>
      <cfthrow type="ccUser" message="Choose a vCard file (.vcf).">
    </cfif>
    <cfif ccSize GT maxBytes>
      <cfthrow type="ccUser" message="The file is larger than 20 MB. Split it, or export the calendars or address books one at a time.">
    </cfif>
    <cfif ccSize EQ 0>
      <cfthrow type="ccUser" message="The file is empty.">
    </cfif>
  </cfif>

  <cfset ccLines = []>
  <cfset ArrayAppend(ccLines, "KIND=" & (ccKind EQ "contacts_file" ? "contacts" : "calendar"))>
  <cfset ArrayAppend(ccLines, "TARGET=" & ccBox.username)>
  <cfset ArrayAppend(ccLines, "COLL=" & ccName)>
  <cfset ArrayAppend(ccLines, "URL=" & (ccKind EQ "calendar_link" ? ccUrl : ""))>
  <cffile action="write" file="#ccDir#/job.head" output="#ArrayToList(ccLines, Chr(10))##Chr(10)#" charset="utf-8" mode="600" addNewLine="yes">

  <cfset ccScript = "cat " & ccDir & "/job.head"
      & (Len(ccUpload) ? " " & ccUpload : "")
      & " | /usr/local/bin/docker exec -i -u www-data hermes_nextcloud php -d memory_limit=1G /opt/hermes/scripts/dav_import.php file > "
      & ccDir & "/job.out 2>&1" & Chr(10)>
  <cffile action="write" file="#ccDir#/job.sh" output="#ccScript#" charset="utf-8" mode="700">
  <cfexecute name="/bin/bash" arguments="#ccDir#/job.sh" variable="ccShOut" timeout="600"></cfexecute>
  <cfif FileExists(ccDir & "/job.out")>
    <cffile action="read" file="#ccDir#/job.out" variable="ccRaw" charset="utf-8">
  </cfif>

  <cfcatch type="ccUser">
    <cfset res.error = cfcatch.message>
  </cfcatch>
  <cfcatch>
    <cfset res.error = "The import could not run: " & cfcatch.message>
  </cfcatch>
</cftry>

<!--- The upload and the job files go first and unconditionally. --->
<cftry>
  <cfif DirectoryExists(ccDir)><cfdirectory action="delete" directory="#ccDir#" recurse="true"></cfif>
  <cfcatch></cfcatch>
</cftry>

<cfif NOT Len(res.error)>
  <cfset ccResult = {"exit": "", "reason": "", "created": "0", "skipped": "0", "failed": "0"}>
  <cfloop list="#ccRaw#" delimiters="#Chr(10)##Chr(13)#" index="ccLine">
    <cfset ccKey = ListFirst(ccLine, "=")>
    <cfif StructKeyExists(ccResult, ccKey)>
      <cfset ccResult[ccKey] = ListLen(ccLine, "=") GT 1 ? ListRest(ccLine, "=") : "">
    </cfif>
  </cfloop>
  <cfset ccWhat = (ccKind EQ "contacts_file") ? "contacts" : "events">
  <cfif ccResult.exit EQ "0">
    <cfset res.state = Val(ccResult.failed) GT 0 ? "warn" : "ok">
    <cfset res.text = Val(ccResult.created) & " " & ccWhat & " imported, "
        & Val(ccResult.skipped) & " skipped (already there)"
        & (Val(ccResult.failed) GT 0 ? ", " & Val(ccResult.failed) & " could not be read" : "")
        & ". Into " & (Len(ccName) ? """" & ccName & """" : (ccKind EQ "contacts_file" ? "the default address book" : "the default calendar"))
        & " of " & ccBox.username & ".">
  <cfelseif ccResult.exit EQ "3">
    <cfset res.state = "warn">
    <cfset res.text = ccResult.reason>
  <cfelseif Len(ccResult.exit)>
    <cfset res.text = ccResult.reason>
  <cfelse>
    <cfset res.text = "No answer from the importer. " & Left(Trim(ccRaw), 300)>
  </cfif>
</cfif>

<cfcontent type="application/json" reset="true"><cfoutput>#SerializeJSON(res)#</cfoutput>
<cfabort>
