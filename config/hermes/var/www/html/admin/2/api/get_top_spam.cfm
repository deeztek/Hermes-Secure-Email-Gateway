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

<!--- AJAX endpoint for the dashboard Top Spam card (#438) - returns JSON.

     For the chosen period: the 10 envelope senders with the most spam, and
     the 10 local recipients that received the most. Spam = msgs.content 'S',
     the same as the Spam line of Messages Processed. A sender whose spam was
     sent from inside (msgs.originating 'Y') is counted separately: that is
     the sign of a compromised account or a misbehaving device.

     The time range uses idx_msgs_time_content (time_num, content). maddr
     holds addresses as varbinary, cast to text here so Lucee does not return
     byte arrays. The window end is rounded to the minute and results are
     cached for up to 5 minutes, as get_message_stats.cfm does. --->

<cfcontent type="application/json">
<cfheader name="Cache-Control" value="no-cache, no-store, must-revalidate">

<cftry>

<cfparam name="url.period" default="24">
<cfset allowedPeriods = "0.25,1,8,12,24,168,336,504,720">
<cfif NOT ListFind(allowedPeriods, url.period)>
    <cfset url.period = "24">
</cfif>
<cfset periodSeconds = Int(url.period * 3600)>
<cfset nowUnix = Int(CreateObject("java", "java.lang.System").currentTimeMillis() / 1000)>
<cfset windowEnd = (Int(nowUnix / 60) + 1) * 60>
<cfset windowStart = windowEnd - periodSeconds>
<cfset cacheSpan = CreateTimeSpan(0, 0, 0, Min(Max(Int(periodSeconds / 12), 60), 300))>

<cfquery name="topSenders" datasource="hermes" cachedwithin="#cacheSpan#">
    SELECT CAST(s.email AS CHAR CHARACTER SET utf8mb4) AS addr,
           COUNT(*) AS n,
           SUM(CASE WHEN m.originating = 'Y' THEN 1 ELSE 0 END) AS from_inside
    FROM msgs m
    INNER JOIN maddr s ON s.id = m.sid
    WHERE m.time_num >= <cfqueryparam cfsqltype="cf_sql_integer" value="#windowStart#">
      AND m.time_num <  <cfqueryparam cfsqltype="cf_sql_integer" value="#windowEnd#">
      AND m.content = 'S'
    GROUP BY m.sid
    ORDER BY n DESC
    LIMIT 10
</cfquery>

<cfquery name="topRecipients" datasource="hermes" cachedwithin="#cacheSpan#">
    SELECT CAST(r.email AS CHAR CHARACTER SET utf8mb4) AS addr,
           COUNT(*) AS n
    FROM msgs m
    INNER JOIN msgrcpt mr ON mr.mail_id = m.mail_id
    INNER JOIN maddr r ON r.id = mr.rid
    WHERE m.time_num >= <cfqueryparam cfsqltype="cf_sql_integer" value="#windowStart#">
      AND m.time_num <  <cfqueryparam cfsqltype="cf_sql_integer" value="#windowEnd#">
      AND m.content = 'S'
      AND mr.is_local = 'Y'
    GROUP BY mr.rid
    ORDER BY n DESC
    LIMIT 10
</cfquery>

<!--- Message History compares time_iso as the database shows it, so the
     link's range comes from the database clock too. --->
<cfquery name="historyRange" datasource="hermes">
    SELECT DATE_FORMAT(FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_integer" value="#windowStart#">), '%Y-%m-%d %H:%i:%s') AS startdate,
           DATE_FORMAT(FROM_UNIXTIME(<cfqueryparam cfsqltype="cf_sql_integer" value="#windowEnd#">), '%Y-%m-%d %H:%i:%s') AS enddate
</cfquery>

<cfset senders = []>
<cfloop query="topSenders">
    <cfset ArrayAppend(senders, {"address": topSenders.addr, "count": Val(topSenders.n), "fromInside": Val(topSenders.from_inside)})>
</cfloop>
<cfset recipients = []>
<cfloop query="topRecipients">
    <cfset ArrayAppend(recipients, {"address": topRecipients.addr, "count": Val(topRecipients.n)})>
</cfloop>

<cfset response = {
    "success": true,
    "period": url.period,
    "senders": senders,
    "recipients": recipients,
    "historyUrl": "view_message_history.cfm?startdate=" & URLEncodedFormat(historyRange.startdate)
        & "&enddate=" & URLEncodedFormat(historyRange.enddate) & "&limit=1000&content_filter=S"
}>

<cfcatch type="any">
    <cflog file="hermes" type="error" text="get_top_spam.cfm: #cfcatch.message# #cfcatch.detail#">
    <cfset response = {
        "success": false,
        "error": "Spam statistics are temporarily unavailable."
    }>
</cfcatch>

</cftry>

<cfoutput>#serializeJSON(response)#</cfoutput>
