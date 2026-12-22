<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Pro Edition.

Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.

You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->

<!--- AJAX endpoint for the dashboard Link Guard Activity chart (#430, Pro).

     Same period and bucket rules as get_message_stats.cfm. The counts come
     from Link Guard's own click log through its management API
     (GET /api/stats with start/end/bucket/tz), which returns one row per
     bucket, verdict and action.

     A warned click that the user then continues is logged twice: once as
     "warned" and once as "proceeded". Rows with action "proceeded" are
     therefore left out of the click totals and the verdict lines, and
     counted only as Proceeded. Expired links are logged with verdict
     "invalid", so they share the Invalid / expired line. --->

<cfcontent type="application/json">
<cfheader name="Cache-Control" value="no-cache, no-store, must-revalidate">

<cftry>

<cfif NOT isDefined("session.edition") OR session.edition NEQ "Pro">
    <cfset response = { "success": false, "reason": "pro", "error": "Link Guard activity requires Hermes SEG Pro." }>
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

<cfif NOT FileExists("/opt/hermes/keys/linkguard_api_key")>
    <cfset response = { "success": false, "reason": "unreachable", "error": "Link Guard is not reachable." }>
    <cfoutput>#serializeJSON(response)#</cfoutput>
    <cfabort>
</cfif>
<cfset lgApi = Trim(FileRead("/opt/hermes/keys/linkguard_api_key"))>

<cfhttp method="GET" url="http://hermes_linkguard:8895/api/stats" timeout="5" throwonerror="false" result="sr">
    <cfhttpparam type="header" name="Authorization" value="Bearer #lgApi#">
    <cfhttpparam type="url" name="start" value="#windowStart#">
    <cfhttpparam type="url" name="end" value="#windowEnd#">
    <cfhttpparam type="url" name="bucket" value="#bucketSeconds#">
    <cfhttpparam type="url" name="tz" value="#tzShift#">
</cfhttp>

<cfset lgData = "">
<cfif IsDefined("sr.statuscode") AND Left(sr.statuscode, 3) EQ "200" AND IsJSON(sr.filecontent)>
    <cfset lgData = DeserializeJSON(sr.filecontent)>
</cfif>
<cfif NOT IsStruct(lgData) OR NOT StructKeyExists(lgData, "rows") OR NOT IsArray(lgData.rows)>
    <cfset response = { "success": false, "reason": "unreachable", "error": "Link Guard is not reachable." }>
    <cfoutput>#serializeJSON(response)#</cfoutput>
    <cfabort>
</cfif>

<!--- Zero-filled series, one slot per bucket. --->
<cfset seriesNames = ["clean", "suspicious", "malicious", "invalid"]>
<cfset series = {}>
<cfset totals = { "clean": 0, "suspicious": 0, "malicious": 0, "invalid": 0, "blocked": 0, "warned": 0, "proceeded": 0 }>
<cfloop array="#seriesNames#" index="name">
    <cfset series[name] = []>
    <cfset ArraySet(series[name], 1, bucketCount, 0)>
</cfloop>

<cfloop array="#lgData.rows#" index="r">
    <cfif IsStruct(r) AND StructKeyExists(r, "k") AND IsNumeric(r.k) AND StructKeyExists(r, "n") AND IsNumeric(r.n)>
        <cfset act = StructKeyExists(r, "action") ? LCase(Trim(r.action)) : "">
        <cfset ver = StructKeyExists(r, "verdict") ? LCase(Trim(r.verdict)) : "">
        <cfif act EQ "blocked" OR act EQ "warned" OR act EQ "proceeded">
            <cfset totals[act] = totals[act] + r.n>
        </cfif>
        <cfif act NEQ "proceeded">
            <cfif NOT ArrayFind(seriesNames, ver)>
                <cfset ver = "invalid">
            </cfif>
            <cfset slot = r.k - firstBucketKey + 1>
            <cfif slot GTE 1 AND slot LE bucketCount>
                <cfset series[ver][slot] = series[ver][slot] + r.n>
                <cfset totals[ver] = totals[ver] + r.n>
            </cfif>
        </cfif>
    </cfif>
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
    "total": totals.clean + totals.suspicious + totals.malicious + totals.invalid,
    "clean": totals.clean,
    "suspicious": totals.suspicious,
    "malicious": totals.malicious,
    "invalid": totals.invalid,
    "blocked": totals.blocked,
    "warned": totals.warned,
    "proceeded": totals.proceeded
}>

<cfcatch type="any">
    <cflog file="hermes" type="error" text="get_linkguard_stats.cfm: #cfcatch.message# #cfcatch.detail#">
    <cfset response = { "success": false, "reason": "error", "error": "Link Guard statistics are temporarily unavailable." }>
</cfcatch>

</cftry>

<cfoutput>#serializeJSON(response)#</cfoutput>
