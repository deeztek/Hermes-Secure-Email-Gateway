<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
Mail archive cleanup settings, for view_system_settings.cfm and
schedule/archive_cleanup.cfm. Sets:
    archiveStart    start deleting when the archive disk reaches this percent
    archiveTarget   stop once it is down to this percent
    archiveMinDays  never delete mail newer than this many days
A missing or unusable value falls back to its default, so the cleanup never
runs on a bad number.
--->
<cfset archiveStart = 90>
<cfset archiveTarget = 85>
<cfset archiveMinDays = 30>

<cfquery name="getArchiveCleanupSettings" datasource="hermes">
SELECT parameter, value FROM system_settings
WHERE parameter IN ('archive_cleanup_start', 'archive_cleanup_target', 'archive_cleanup_min_days')
</cfquery>
<cfset archiveStored = {}>
<cfloop query="getArchiveCleanupSettings">
    <cfset archiveStored[getArchiveCleanupSettings.parameter] = Trim(getArchiveCleanupSettings.value)>
</cfloop>

<cfif StructKeyExists(archiveStored, "archive_cleanup_start") AND StructKeyExists(archiveStored, "archive_cleanup_target")
      AND REFind("^[0-9]{1,2}$", archiveStored["archive_cleanup_start"]) AND REFind("^[0-9]{1,2}$", archiveStored["archive_cleanup_target"])
      AND archiveStored["archive_cleanup_start"] GTE 50 AND archiveStored["archive_cleanup_start"] LTE 95
      AND archiveStored["archive_cleanup_target"] GTE 40 AND archiveStored["archive_cleanup_target"] LT archiveStored["archive_cleanup_start"]>
    <cfset archiveStart = Int(archiveStored["archive_cleanup_start"])>
    <cfset archiveTarget = Int(archiveStored["archive_cleanup_target"])>
</cfif>
<cfif StructKeyExists(archiveStored, "archive_cleanup_min_days")
      AND REFind("^[0-9]{1,4}$", archiveStored["archive_cleanup_min_days"]) AND archiveStored["archive_cleanup_min_days"] GTE 1
      AND archiveStored["archive_cleanup_min_days"] LTE 3650>
    <cfset archiveMinDays = Int(archiveStored["archive_cleanup_min_days"])>
</cfif>
