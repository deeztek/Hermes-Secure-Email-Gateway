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
REDIRECTS AND FORWARDS (#414): every place a mailbox's mail is sent on to
another address, for the Mailbox Rules page. Read only; the Disable / Enable
buttons post to inc/redirect_forward_actions.cfm.

Sources, as generate_sieve_user.cfm and generate_sieve_global.cfm read them:
  forwarding  user_forwarding (user console > Forwarding, #411); keep_copy
  user rule   sieve_rules scope='user' + a sieve_rule_actions 'redirect'
  global rule sieve_rules scope='global' + a 'redirect' (every mailbox)

A rule keeps a copy only if it also has a Keep or Move to folder action: a
plain Sieve redirect cancels the implicit keep. Rows whose destination has
no mailbox are flagged; the user generator writes no forward for them, and
same-domain redirects from the user console require one.

Sets: rfRows (query), rfDomains (sorted array of the mailbox domains).
--->
<cfquery name="rfRows" datasource="hermes">
    SELECT 'forwarding' AS src, f.username AS mailbox, CAST(NULL AS SIGNED) AS rule_id,
           '' AS rule_name, f.forward_to AS destination, f.keep_copy AS copy_kept,
           f.enabled AS enabled,
           (SELECT COUNT(*) FROM mailboxes d WHERE d.username = f.forward_to) AS dest_has_mailbox
    FROM user_forwarding f
    WHERE f.forward_to IS NOT NULL AND f.forward_to <> ''
    UNION ALL
    SELECT IF(r.scope = 'global', 'global', 'rule') AS src,
           IF(r.scope = 'global', '', r.username) AS mailbox, r.id AS rule_id,
           r.rule_name, a.action_value AS destination,
           (SELECT COUNT(*) FROM sieve_rule_actions k
             WHERE k.rule_id = r.id AND k.action_type IN ('keep', 'fileinto')) AS copy_kept,
           r.enabled AS enabled,
           (SELECT COUNT(*) FROM mailboxes d WHERE d.username = a.action_value) AS dest_has_mailbox
    FROM sieve_rules r
    INNER JOIN sieve_rule_actions a ON a.rule_id = r.id AND a.action_type = 'redirect'
    WHERE r.scope IN ('user', 'global')
    ORDER BY mailbox, src, rule_name
</cfquery>

<cfset rfDomainSet = {}>
<cfloop query="rfRows">
    <cfif Find("@", rfRows.mailbox)>
        <cfset rfDomainSet[LCase(ListLast(rfRows.mailbox, "@"))] = true>
    </cfif>
</cfloop>
<cfset rfDomains = StructKeyArray(rfDomainSet)>
<cfset ArraySort(rfDomains, "textnocase")>
