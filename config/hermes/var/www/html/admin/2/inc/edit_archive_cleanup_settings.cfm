<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!--- Validates and saves the Mail Archive Cleanup card (view_system_settings.cfm).
      Sets session.m: 38 saved, 39 start, 40 target, 41 minimum age. --->
<cfparam name="form.archive_cleanup_start" default="">
<cfparam name="form.archive_cleanup_target" default="">
<cfparam name="form.archive_cleanup_min_days" default="">
<cfset acStart = Trim(form.archive_cleanup_start)>
<cfset acTarget = Trim(form.archive_cleanup_target)>
<cfset acDays = Trim(form.archive_cleanup_min_days)>

<cfif NOT REFind("^[0-9]{1,2}$", acStart) OR acStart LT 50 OR acStart GT 95>
    <cfset session.m = 39>
<cfelseif NOT REFind("^[0-9]{1,2}$", acTarget) OR acTarget LT 40 OR acTarget GTE acStart>
    <cfset session.m = 40>
<cfelseif NOT REFind("^[0-9]{1,4}$", acDays) OR acDays LT 1 OR acDays GT 3650>
    <cfset session.m = 41>
<cfelse>
    <cfset acValues = {"archive_cleanup_start": Int(acStart), "archive_cleanup_target": Int(acTarget), "archive_cleanup_min_days": Int(acDays)}>
    <cfloop collection="#acValues#" item="acName">
        <cfquery datasource="hermes">
        INSERT INTO system_settings (parameter, value)
        VALUES (<cfqueryparam cfsqltype="cf_sql_varchar" value="#LCase(acName)#">, <cfqueryparam cfsqltype="cf_sql_varchar" value="#acValues[acName]#">)
        ON DUPLICATE KEY UPDATE value = VALUES(value)
        </cfquery>
    </cfloop>
    <cfset session.m = 38>
</cfif>
