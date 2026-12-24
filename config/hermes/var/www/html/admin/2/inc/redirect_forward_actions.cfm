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
REDIRECTS AND FORWARDS: DISABLE / ENABLE (#414)
Posted by the Redirects and Forwards card on the Mailbox Rules page.

  rf_source  forwarding | rule
  rf_key     the mailbox address (forwarding) or the sieve_rules id (rule)
  rf_enable  1 or 0

Only a user's own forwarding or a user rule that redirects can be changed
here; global rules keep their own toggle above. Disabling a rule disables the
whole rule, its other actions too, the same as the user's own switch. The
user's Sieve script is regenerated, and the change is written to the console
log (System Logs, facility console) with the administrator's name.
--->
<cfset rfSource = StructKeyExists(form, "rf_source") ? Trim(form.rf_source) : "">
<cfset rfKey = StructKeyExists(form, "rf_key") ? Trim(form.rf_key) : "">
<cfset rfEnable = StructKeyExists(form, "rf_enable") ? Trim(form.rf_enable) : "">
<cfset rfUser = "">
<cfset rfDest = "">
<cfset rfWhat = "">

<cfif NOT ListFind("forwarding,rule", rfSource) OR NOT ListFind("0,1", rfEnable)>
    <cfset session.m = 52>
    <cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
</cfif>

<cfif rfSource EQ "forwarding">
    <cfif Len(rfKey) GT 255 OR NOT IsValid("email", rfKey)>
        <cfset session.m = 52>
        <cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
    </cfif>
    <cfquery name="rfFind" datasource="hermes">
        SELECT username, forward_to FROM user_forwarding
        WHERE username = <cfqueryparam value="#rfKey#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <cfif rfFind.recordcount NEQ 1>
        <cfset session.m = 52>
        <cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
    </cfif>
    <cfquery datasource="hermes">
        UPDATE user_forwarding SET enabled = <cfqueryparam value="#rfEnable#" cfsqltype="cf_sql_tinyint">
        WHERE username = <cfqueryparam value="#rfFind.username#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <cfset rfUser = rfFind.username>
    <cfset rfDest = rfFind.forward_to>
    <cfset rfWhat = "forwarding">
<cfelse>
    <cfif NOT REFind("^[0-9]{1,10}$", rfKey)>
        <cfset session.m = 52>
        <cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
    </cfif>
    <cfquery name="rfFind" datasource="hermes">
        SELECT r.id, r.username, r.rule_name,
               (SELECT a.action_value FROM sieve_rule_actions a
                 WHERE a.rule_id = r.id AND a.action_type = 'redirect'
                 ORDER BY a.action_order, a.id LIMIT 1) AS destination
        FROM sieve_rules r
        WHERE r.id = <cfqueryparam value="#rfKey#" cfsqltype="cf_sql_integer">
          AND r.scope = 'user'
          AND r.username IS NOT NULL
    </cfquery>
    <cfif rfFind.recordcount NEQ 1 OR NOT Len(rfFind.destination)>
        <cfset session.m = 52>
        <cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
    </cfif>
    <cfquery datasource="hermes">
        UPDATE sieve_rules SET enabled = <cfqueryparam value="#rfEnable#" cfsqltype="cf_sql_tinyint">
        WHERE id = <cfqueryparam value="#rfFind.id#" cfsqltype="cf_sql_integer">
          AND scope = 'user'
    </cfquery>
    <cfset rfUser = rfFind.username>
    <cfset rfDest = rfFind.destination>
    <cfset rfWhat = "mail filter rule """ & rfFind.rule_name & """">
</cfif>

<cfset sieveUsername = rfUser>
<cftry>
    <cfinclude template="generate_sieve_user.cfm">
    <cfcatch type="any">
        <cfset session.m = 53>
        <cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
    </cfcatch>
</cftry>

<cfset rfAdmin = StructKeyExists(session, "adminUsername") ? session.adminUsername :
                 (StructKeyExists(session, "username") ? session.username : "unknown")>
<!--- To System Logs (facility console) through hermes_syslog's logger, the
     same route as Remote Syslog's test message. The line holds a rule name
     the user typed, so it goes in on stdin, never on the command line. --->
<cfset rfLine = "Hermes admin " & rfAdmin
    & (rfEnable EQ 1 ? " enabled " : " disabled ") & rfWhat
    & " of " & rfUser & " (redirects to " & rfDest & ")">
<cfset rfLine = Left(REReplace(rfLine, "[\x00-\x1F\x7F]", " ", "ALL"), 900)>
<cfset rfTok = LCase(Replace(CreateUUID(), "-", "", "all"))>
<cfset rfLog = "/opt/hermes/tmp/" & rfTok & "_rflog.txt">
<cfset rfSh = "/opt/hermes/tmp/" & rfTok & "_rflog.sh">
<cftry>
    <cffile action="write" file="#rfLog#" output="#rfLine#" charset="utf-8" mode="600" addNewLine="yes">
    <cffile action="write" file="#rfSh#" charset="utf-8" mode="700"
        output="/usr/local/bin/docker exec -i hermes_syslog /usr/bin/logger -d -n 127.0.0.1 -P 514 -t console < #rfLog#">
    <cfexecute name="/bin/bash" arguments="#rfSh#" variable="rfOut" timeout="20"></cfexecute>
    <cfcatch type="any"></cfcatch>
</cftry>
<cftry><cfif FileExists(rfLog)><cffile action="delete" file="#rfLog#"></cfif><cfcatch></cfcatch></cftry>
<cftry><cfif FileExists(rfSh)><cffile action="delete" file="#rfSh#"></cfif><cfcatch></cfcatch></cftry>

<cfset session.m = (rfEnable EQ 1) ? 51 : 50>
<cflocation url="view_sieve_rules.cfm##redirectsForwards" addtoken="no">
