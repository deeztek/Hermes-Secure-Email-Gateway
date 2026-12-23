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
DETAILED MESSAGE PROCESSING LOGGING (#333), shared by the card and the action.

The switch is one file in the body milter's config folder. It holds the Unix
time at which detailed logging turns itself off. The milter reads it once per
message (one stat) and logs at debug level until that time: why a disclaimer,
signature, external banner or Link Guard step did not apply, and a summary per
message. Off = the file holds 0 or is missing. Nothing else stores the state.
--->
<cfset dlFile = "/etc/hermes/body_milter/detailed_logging">
<cfset dlDurations = "1,4,24">
<cfset dlNow = Int(createObject("java", "java.lang.System").currentTimeMillis() / 1000)>
<cfset dlUntil = 0>
<cfif FileExists(dlFile)>
    <cftry>
        <cfset dlRaw = Trim(FileRead(dlFile, "us-ascii"))>
        <cfif REFind("^[0-9]{1,12}$", dlRaw)>
            <cfset dlUntil = Val(dlRaw)>
        </cfif>
        <cfcatch type="any"><cfset dlUntil = 0></cfcatch>
    </cftry>
</cfif>
<cfset dlOn = dlUntil GT dlNow>
<cfset dlUntilText = "">
<cfif dlOn>
    <cfset dlUntilText = DateTimeFormat(createObject("java", "java.util.Date").init(JavaCast("long", dlUntil * 1000)), "mm/dd/yyyy HH:nn")>
</cfif>
