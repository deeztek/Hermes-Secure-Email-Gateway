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

<cfcontent type="application/json; charset=utf-8" reset="true">
<cfheader name="X-Content-Type-Options" value="nosniff">

<!---
GET MAILBOX DELEGATES JSON (#427) - AJAX endpoint for the Delegates modal.
Expects form.id (owner mailbox id). Returns the current delegates, the
mailboxes that may be added (active user mailboxes on any mailbox domain,
#436; the owner's domain first so the picker can group them), and whether
Mailbox Sharing is on (Full Access needs it).

The action handler re-derives the candidate set server-side, so this is a
convenience for the picker, not the security boundary. JSON is built by
hand with lowercase keys (SerializeJSON would uppercase struct keys);
SerializeJSON is used only on scalar strings, where it quotes and escapes
correctly. JSStringFormat would turn an apostrophe into \', invalid JSON.
--->

<cfparam name="form.id" default="">
<cfif form.id EQ "" OR NOT IsNumeric(form.id)>
    <cfoutput>{"error": "Invalid mailbox ID"}</cfoutput>
    <cfabort>
</cfif>

<cfquery name="getDjOwner" datasource="hermes">
    SELECT id, username, domain_id
    FROM mailboxes
    WHERE id = <cfqueryparam value="#form.id#" cfsqltype="cf_sql_integer">
    AND mailbox_type = 'user'
</cfquery>
<cfif getDjOwner.recordcount LT 1>
    <cfoutput>{"error": "Mailbox not found"}</cfoutput>
    <cfabort>
</cfif>

<cfquery name="getDjSharing" datasource="hermes">
    SELECT value2 FROM parameters2
    WHERE module = 'dovecot' AND parameter = 'sharing.enabled'
</cfquery>
<cfset djSharing = (getDjSharing.recordcount GTE 1 AND getDjSharing.value2 EQ "yes")>

<cfquery name="getDjDelegates" datasource="hermes">
    SELECT LOWER(delegate_username) AS delegate_username, full_access, send_as
    FROM mailbox_delegates
    WHERE owner_username = <cfqueryparam value="#LCase(Trim(getDjOwner.username))#" cfsqltype="cf_sql_varchar">
    ORDER BY delegate_username ASC
</cfquery>

<!--- Any domain (#436). Same rule as the save handler in
     mailbox_delegate_actions.cfm: active user mailboxes, not the owner. --->
<cfquery name="getDjCandidates" datasource="hermes">
    SELECT LOWER(username) AS username, name,
           LOWER(SUBSTRING_INDEX(username, '@', -1)) AS mbx_domain
    FROM mailboxes
    WHERE mailbox_type = 'user'
    AND active = 1
    AND LOWER(username) <> <cfqueryparam value="#LCase(Trim(getDjOwner.username))#" cfsqltype="cf_sql_varchar">
    ORDER BY CASE WHEN domain_id = <cfqueryparam value="#getDjOwner.domain_id#" cfsqltype="cf_sql_integer"> THEN 0 ELSE 1 END,
             mbx_domain ASC, username ASC
</cfquery>

<cfset djDelegates = []>
<cfloop query="getDjDelegates">
    <cfset ArrayAppend(djDelegates,
        '{"user": ' & SerializeJSON(ToString(delegate_username)) & ', "fa": ' & Val(full_access) & ', "sa": ' & Val(send_as) & '}')>
</cfloop>

<cfset djCandidates = []>
<cfloop query="getDjCandidates">
    <cfset ArrayAppend(djCandidates,
        '{"user": ' & SerializeJSON(ToString(username)) & ', "name": ' & SerializeJSON(ToString(name)) & ', "domain": ' & SerializeJSON(ToString(mbx_domain)) & '}')>
</cfloop>

<cfoutput>
<cfprocessingdirective suppresswhitespace="true">
{
    "id": #getDjOwner.id#,
    "username": #SerializeJSON(ToString(getDjOwner.username))#,
    "domain": #SerializeJSON(ToString(LCase(ListLast(Trim(getDjOwner.username), "@"))))#,
    "sharing": #djSharing ? "true" : "false"#,
    "delegates": [#ArrayToList(djDelegates, ",")#],
    "candidates": [#ArrayToList(djCandidates, ",")#]
}
</cfprocessingdirective>
</cfoutput>
<cfabort>
