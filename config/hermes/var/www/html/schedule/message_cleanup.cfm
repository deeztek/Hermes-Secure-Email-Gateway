<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2021. All Rights Reserved.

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

<!--- #276 no-login Pro lapse enforcement. message_cleanup runs @daily on EVERY
     edition and its core job (disk-full protection) makes it a task an operator
     cannot safely disable. The mis-keyed inline copies of the retention/license
     functions that used to live at the bottom of this file were DEAD code (a
     stale fork of schedule/retention_policy_functions.cfm, never called by the
     body) and were removed in this change. We now include the CANONICAL
     functions and, when the cached license is not valid, tear down the
     body-milter Pro features (disclaimers, org sigs, Link Guard) so an
     unattended box stops running them with no console traffic. Idempotent; this
     file is fingerprinted (pro_templates.json) so removing the hook trips tamper
     detection. Login-time counterpart is in setsession.cfm. --->
<cfinclude template="retention_policy_functions.cfm">
<cfif NOT isRetentionEnabled()>
    <cfinclude template="/admin/2/inc/pro_milter_enforce.cfm">
<cfelse>
    <!--- Valid license: rebuild any Pro map a past teardown left empty. --->
    <cfmodule template="/admin/2/inc/pro_milter_heal.cfm">
</cfif>

<!--- The mail archive is cleaned up hourly by archive_cleanup.cfm. --->

<cfquery name="getlogretention" datasource="hermes">
select parameter, value2, module from parameters2 where parameter = 'system_log_retention' limit 1
</cfquery>

<!--- Retention in days. The console offers 7 to 180; anything else in the
     table (empty, text, 0) falls back to 30 rather than deleting everything. --->
<cfset TheLogRetention = Trim(getlogretention.value2)>
<cfif NOT isValid("integer", TheLogRetention) OR TheLogRetention LT 1 OR TheLogRetention GT 3650>
<cfset TheLogRetention = 30>
</cfif>

<cfset datenow=#DateFormat(Now(),"yyyy-mm-dd")#>
<cfset datepast = DateAdd("d", -TheLogRetention, CreateDate(Year(Now()), Month(Now()), Day(Now())))>
<cfoutput>Date Now: #datenow#</cfoutput><br>
<cfoutput>Syslog #TheLogRetention#: #DateFormat(datepast, "yyyy-mm-dd")#</cfoutput><br>

<!--- Delete in batches of 10,000 rows (#184). One DELETE of millions of rows
     held the table for minutes and blocked log writes. With the ReceivedAt
     index each batch is quick, and logging goes on between batches. The cap
     of 2,000 batches (20 million rows) keeps a run from going on forever;
     anything left is picked up the next night. --->
<cfset syslogDeleted = 0>
<cfloop from="1" to="2000" index="syslogBatch">
<cfquery name="deleteoldlogs" datasource="syslog" result="deleteoldlogsResult">
DELETE FROM SystemEvents
WHERE ReceivedAt < <cfqueryparam value="#datepast#" cfsqltype="cf_sql_timestamp">
LIMIT 10000
</cfquery>
<cfset syslogBatchRows = Val(deleteoldlogsResult.recordcount)>
<cfset syslogDeleted = syslogDeleted + syslogBatchRows>
<cfif syslogBatchRows LT 10000><cfbreak></cfif>
</cfloop>
<cfoutput>Syslog rows deleted: #syslogDeleted#</cfoutput><br>

<!--- Ban history (#431): keep 90 days, the same as Link Guard's clicks. Open
     bans (no unbanned_at) are kept however old they are. --->
<cftry>
<cfquery name="pruneBanLog" datasource="hermes" result="pruneBanLogResult">
DELETE FROM fail2ban_ban_log
WHERE banned_at < DATE_SUB(NOW(), INTERVAL 90 DAY)
AND unbanned_at IS NOT NULL
</cfquery>
<cfoutput>Ban history rows deleted: #Val(pruneBanLogResult.recordcount)#</cfoutput><br>
<cfcatch type="any">
<cflog file="hermes" type="error" text="message_cleanup.cfm: ban history prune failed: #cfcatch.message#">
</cfcatch>
</cftry>

<!--- Send Telemetry If Enabled --->
<cfinclude template="/admin/2/inc/send_telemetry.cfm">
