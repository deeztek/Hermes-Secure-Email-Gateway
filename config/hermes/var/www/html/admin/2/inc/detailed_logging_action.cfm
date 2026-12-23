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
DETAILED MESSAGE PROCESSING LOGGING ACTIONS (#333), included by
view_system_logs.cfm for action = detailed_logging_on | detailed_logging_off.
Validates the duration against the offered list. Result in session.dlMsg /
session.dlMsgType. Ends with cflocation.
--->
<cfinclude template="get_detailed_logging.cfm">

<cfif action is "detailed_logging_on">
    <cfif NOT StructKeyExists(form, "dl_hours") OR NOT ListFind(dlDurations, Trim(form.dl_hours))>
        <cfset session.dlMsgType = "danger">
        <cfset session.dlMsg = "Choose one of the durations in the list.">
        <cflocation url="view_system_logs.cfm##detailedLogging" addtoken="no">
    </cfif>
    <cfset dlNewUntil = dlNow + (Val(Trim(form.dl_hours)) * 3600)>
<cfelse>
    <cfset dlNewUntil = 0>
</cfif>

<cftry>
    <cffile action="write" file="#dlFile#" output="#dlNewUntil#" addnewline="no" charset="us-ascii">
    <cfif dlNewUntil GT 0>
        <cfset session.dlMsgType = "success">
        <cfset session.dlMsg = "Detailed message processing logging is on for #Val(Trim(form.dl_hours))# hour(s). It turns itself off at " & DateTimeFormat(createObject("java", "java.util.Date").init(JavaCast("long", dlNewUntil * 1000)), "mm/dd/yyyy HH:nn") & ".">
    <cfelse>
        <cfset session.dlMsgType = "success">
        <cfset session.dlMsg = "Detailed message processing logging is off.">
    </cfif>
    <cfcatch type="any">
        <cfset session.dlMsgType = "danger">
        <cfset session.dlMsg = "Could not save the setting: the body milter configuration folder is not writable.">
    </cfcatch>
</cftry>
<cflocation url="view_system_logs.cfm##detailedLogging" addtoken="no">
