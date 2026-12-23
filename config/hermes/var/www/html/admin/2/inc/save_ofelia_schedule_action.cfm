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
SAVE OFELIA JOB SCHEDULE (AJAX endpoint, #343)
Changes one ofelia_jobs.schedule and regenerates /etc/ofelia/config.ini via
inc/ofelia_generate_config.cfm (which also restarts hermes_ofelia), the same
way the enable/disable toggle does. Restores the old value if that fails.

Input (form):
  - job_name : full bracketed job_name as stored (e.g. [job-exec "x"])
  - shape    : interval | daily | hourly
  - n, unit  : interval length, unit s | m | h        (interval)
  - hh, mm   : hour 0-23 and minute 0-59               (daily; hourly uses mm)

The schedule string is built here from those fields (inc/ofelia_schedule_
functions.cfm); none is taken from the browser. Refused: unknown job, a job
whose schedule another page owns, a stored schedule set outside the console,
values outside the floors and ceiling.

Output: application/json { success, schedule, human, unchanged, error }
--->
<cfinclude template="ofelia_schedule_functions.cfm">
<cfset responsePayload = "">
<cfset f = {}>
<cfloop list="job_name,shape,n,unit,hh,mm" index="k">
    <cfset f[k] = StructKeyExists(form, k) ? Trim(form[k]) : "">
</cfloop>

<cfif f.job_name EQ "" OR NOT ListFind("interval,daily,hourly", f.shape)>
    <cfset responsePayload = SerializeJSON({"success": false, "error": "Choose Every, Daily at or Hourly at."})>
<cfelse>

<cfquery name="getJob" datasource="hermes">
    SELECT job_name, schedule FROM ofelia_jobs
    WHERE job_name = <cfqueryparam value="#f.job_name#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif getJob.recordcount NEQ 1>
    <cfset responsePayload = SerializeJSON({"success": false, "error": "Task not found."})>
<cfelse>
    <cfset displayName = ofeliaJobDisplayName(getJob.job_name)>
    <cfset oldSchedule = getJob.schedule>
    <cfset cur = parseOfeliaSchedule(oldSchedule)>

    <cfif StructKeyExists(ofeliaScheduleOwners, displayName)>
        <cfset responsePayload = SerializeJSON({"success": false, "error": "This schedule is set on the " & ofeliaScheduleOwners[displayName].label & " page."})>
    <cfelseif cur.shape EQ "other">
        <cfset responsePayload = SerializeJSON({"success": false, "error": "This schedule was set outside the console and cannot be edited here."})>
    <cfelse>
        <cfset built = buildOfeliaSchedule(f.shape, f.n, f.unit, f.hh, f.mm, cur.lead, ofeliaFloorSeconds(displayName))>
        <cfif NOT built.ok>
            <cfset responsePayload = SerializeJSON({"success": false, "error": built.error})>
        <cfelseif built.schedule EQ oldSchedule>
            <cfset responsePayload = SerializeJSON({"success": true, "unchanged": true, "schedule": built.schedule, "human": humanizeOfeliaSchedule(built.schedule)})>
        <cfelse>
            <cftry>
                <cfquery datasource="hermes">
                    UPDATE ofelia_jobs
                    SET schedule = <cfqueryparam value="#built.schedule#" cfsqltype="cf_sql_varchar">
                    WHERE job_name = <cfqueryparam value="#getJob.job_name#" cfsqltype="cf_sql_varchar">
                </cfquery>
                <cfsavecontent variable="_regenOutput">
                    <cfinclude template="ofelia_generate_config.cfm">
                </cfsavecontent>
                <cfset responsePayload = SerializeJSON({"success": true, "unchanged": false, "schedule": built.schedule, "human": humanizeOfeliaSchedule(built.schedule)})>
            <cfcatch type="any">
                <cftry>
                    <cfquery datasource="hermes">
                        UPDATE ofelia_jobs
                        SET schedule = <cfqueryparam value="#oldSchedule#" cfsqltype="cf_sql_varchar">
                        WHERE job_name = <cfqueryparam value="#getJob.job_name#" cfsqltype="cf_sql_varchar">
                    </cfquery>
                <cfcatch type="any"></cfcatch>
                </cftry>
                <cfset responsePayload = SerializeJSON({"success": false, "error": "The scheduler configuration could not be regenerated, so the old schedule was kept: " & cfcatch.message})>
            </cfcatch>
            </cftry>
        </cfif>
    </cfif>
</cfif>
</cfif>

<cfcontent type="application/json" reset="true"><cfoutput>#responsePayload#</cfoutput>
