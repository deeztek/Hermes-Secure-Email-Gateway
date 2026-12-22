<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Pro Edition.

Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.

You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->

<!--- AJAX endpoint for the dashboard Intrusion Prevention Activity chart
     (#431, Pro).

     Same period and bucket rules as get_message_stats.cfm. Bans come from
     fail2ban_ban_log, which keeps a row per ban after the unban (history
     starts at the v261214 upgrade). Currently banned comes from
     fail2ban_ips, the live list. A repeat offender is an address banned 3
     or more times in the period, counting each jail's ban separately. --->

<cfcontent type="application/json">
<cfheader name="Cache-Control" value="no-cache, no-store, must-revalidate">

<cftry>

<cfif NOT isDefined("session.edition") OR session.edition NEQ "Pro">
    <cfset response = { "success": false, "reason": "pro", "error": "Intrusion Prevention activity requires Hermes SEG Pro." }>
    <cfoutput>#serializeJSON(response)#</cfoutput>
    <cfabort>
</cfif>

<cfparam name="url.period" default="24">
<cfparam name="url.tz" default="0">

<!--- Period (hours) -> bucket size (seconds). Keep in step with get_message_stats.cfm. --->
<cfset bucketFor = {
    "0.25": 60,
    "1":    300,
    "8":    900,
    "12":   1800,
    "24":   3600,
    "168":  21600,
    "336":  43200,
    "504":  86400,
    "720":  86400
}>
<cfif NOT StructKeyExists(bucketFor, url.period)>
    <cfset url.period = "24">
</cfif>
<cfset bucketSeconds = bucketFor[url.period]>

<cfif NOT IsValid("integer", url.tz) OR Abs(url.tz) GT 840>
    <cfset url.tz = 0>
</cfif>
<cfset tzShift = -1 * url.tz * 60>

<cfset nowUnix = Int(CreateObject("java", "java.lang.System").currentTimeMillis() / 1000)>
<cfset bucketCount = Int(url.period * 3600 / bucketSeconds)>
<cfset lastBucketKey = Int((nowUnix + tzShift) / bucketSeconds)>
<cfset firstBucketKey = lastBucketKey - bucketCount + 1>
<cfset windowStart = firstBucketKey * bucketSeconds - tzShift>
<cfset windowEnd = (lastBucketKey + 1) * bucketSeconds - tzShift>

<cfquery name="getBuckets" datasource="hermes">
    SELECT
        FLOOR((UNIX_TIMESTAMP(banned_at) + <cfqueryparam cfsqltype="cf_sql_integer" value="#tzShift#">) / <cfqueryparam cfsqltype="cf_sql_integer" value="#bucketSeconds#">) AS bucket_key,
        jail,
        COUNT(*) AS n
    FROM fail2ban_ban_log
    WHERE banned_at >= FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_integer" value="#windowStart#">)
      AND banned_at <  FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_integer" value="#windowEnd#">)
    GROUP BY bucket_key, jail
</cfquery>

<cfquery name="getJailNames" datasource="hermes">
    SELECT jail_name, display_name FROM intrusion_prevention_jails
</cfquery>
<cfset jailLabel = {}>
<cfloop query="getJailNames">
    <cfset jailLabel[getJailNames.jail_name] = Len(Trim(getJailNames.display_name)) ? getJailNames.display_name : getJailNames.jail_name>
</cfloop>

<cfquery name="getCurrent" datasource="hermes">
    SELECT COUNT(DISTINCT ip) AS n FROM fail2ban_ips
</cfquery>

<cfquery name="getRepeat" datasource="hermes">
    SELECT ip, COUNT(*) AS n
    FROM fail2ban_ban_log
    WHERE banned_at >= FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_integer" value="#windowStart#">)
      AND banned_at <  FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_integer" value="#windowEnd#">)
    GROUP BY ip
    HAVING COUNT(*) >= 3
    ORDER BY n DESC, ip
</cfquery>

<!--- One zero-filled series per jail that banned in the period. --->
<cfset seriesByJail = {}>
<cfset jailTotals = {}>
<cfset jailOrder = []>
<cfset grandTotal = 0>
<cfloop query="getBuckets">
    <cfset slot = getBuckets.bucket_key - firstBucketKey + 1>
    <cfif slot GTE 1 AND slot LE bucketCount>
        <cfset j = Len(Trim(getBuckets.jail)) ? getBuckets.jail : "(none)">
        <cfif NOT StructKeyExists(seriesByJail, j)>
            <cfset seriesByJail[j] = []>
            <cfset ArraySet(seriesByJail[j], 1, bucketCount, 0)>
            <cfset jailTotals[j] = 0>
            <cfset ArrayAppend(jailOrder, j)>
        </cfif>
        <cfset seriesByJail[j][slot] = seriesByJail[j][slot] + getBuckets.n>
        <cfset jailTotals[j] = jailTotals[j] + getBuckets.n>
        <cfset grandTotal = grandTotal + getBuckets.n>
    </cfif>
</cfloop>

<!--- Jails by bans in the period, most first. --->
<cfset sortedJails = StructSort(jailTotals, "numeric", "desc")>
<cfset series = []>
<cfset topJails = []>
<cfloop array="#sortedJails#" index="j">
    <cfset lbl = StructKeyExists(jailLabel, j) ? jailLabel[j] : j>
    <cfset ArrayAppend(series, { "jail": j, "label": lbl, "data": seriesByJail[j] })>
    <cfif ArrayLen(topJails) LT 5>
        <cfset ArrayAppend(topJails, { "label": lbl, "count": jailTotals[j] })>
    </cfif>
</cfloop>

<cfset repeatList = []>
<cfloop query="getRepeat" endrow="5">
    <cfset ArrayAppend(repeatList, { "ip": getRepeat.ip, "count": getRepeat.n })>
</cfloop>

<cfset bucketStarts = []>
<cfloop from="0" to="#bucketCount - 1#" index="i">
    <cfset ArrayAppend(bucketStarts, (firstBucketKey + i) * bucketSeconds - tzShift)>
</cfloop>

<cfset response = {
    "success": true,
    "period": url.period,
    "bucketSeconds": bucketSeconds,
    "buckets": bucketStarts,
    "series": series,
    "total": grandTotal,
    "current": Val(getCurrent.n),
    "topJails": topJails,
    "repeatCount": getRepeat.recordcount,
    "repeatOffenders": repeatList
}>

<cfcatch type="any">
    <cflog file="hermes" type="error" text="get_ips_stats.cfm: #cfcatch.message# #cfcatch.detail#">
    <cfset response = { "success": false, "reason": "error", "error": "Intrusion Prevention statistics are temporarily unavailable." }>
</cfcatch>

</cftry>

<cfoutput>#serializeJSON(response)#</cfoutput>
