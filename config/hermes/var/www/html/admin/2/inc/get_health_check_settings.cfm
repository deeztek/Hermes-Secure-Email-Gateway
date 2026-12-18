<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
Health check limits, for view_system_notifications.cfm and the two checks in
schedule/ (health_check_disk.cfm, health_check_mailqueue.cfm). Sets:
    diskThreshold        warn when a disk reaches this percent used
    mailqueueThreshold   warn when more than this many messages are queued
A missing or unusable value falls back to its default.
--->
<cfset diskThreshold = 85>
<cfset mailqueueThreshold = 20>

<cfquery name="getHealthCheckSettings" datasource="hermes">
SELECT parameter, value FROM system_settings
WHERE parameter IN ('disk_alert_threshold', 'mailqueue_alert_threshold')
</cfquery>
<cfloop query="getHealthCheckSettings">
    <cfset hcValue = Trim(getHealthCheckSettings.value)>
    <cfif getHealthCheckSettings.parameter IS "disk_alert_threshold"
          AND REFind("^[0-9]{1,2}$", hcValue) AND hcValue GTE 50 AND hcValue LTE 98>
        <cfset diskThreshold = Int(hcValue)>
    <cfelseif getHealthCheckSettings.parameter IS "mailqueue_alert_threshold"
          AND REFind("^[0-9]{1,6}$", hcValue) AND hcValue GTE 1 AND hcValue LTE 100000>
        <cfset mailqueueThreshold = Int(hcValue)>
    </cfif>
</cfloop>
