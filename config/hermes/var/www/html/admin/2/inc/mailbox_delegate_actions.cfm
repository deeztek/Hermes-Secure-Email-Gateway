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
MAILBOX DELEGATES ACTION HANDLER (#427)

Included by view_mailboxes.cfm for:
  - save_mailbox_delegates    : replace the owner's delegate set with the
                                submitted one (diffed, not rewritten)
  - rebuild_mailbox_delegates : rewrite the owner's ACL files and
                                subscriptions from the DB

A delegate is another active user mailbox, on any mailbox domain (#436;
before v261214 only the owner's domain). Per delegate:
  - full_access : lrswtie on INBOX and every folder, listed and subscribed
                  under Shared/<owner>. Needs Mailbox Sharing enabled,
                  because without it Dovecot has no ACL plugin and no
                  shared namespace. Removing is always allowed.
  - send_as     : (sender = owner, login_user = delegate) in
                  sender_login_maps, so the delegate may put the owner's
                  address in From on the submission port.

Granting is admin-only by design; the user portal shows the result
read-only (users/2/view_shared_folders.cfm).

Form fields: owner_mailbox_id, row_count, and per row N (1..row_count):
d_N (delegate address), fa_N and sa_N (checkbox, "1" when ticked). A row
with neither box ticked removes that delegate.
--->

<cfparam name="form.owner_mailbox_id" default="">
<cfif NOT IsNumeric(form.owner_mailbox_id)>
    <cfset session.m = 65>
    <cflocation url="view_mailboxes.cfm" addtoken="no">
</cfif>

<cfquery name="getDlgOwner" datasource="hermes">
    SELECT id, username, domain_id
    FROM mailboxes
    WHERE id = <cfqueryparam value="#form.owner_mailbox_id#" cfsqltype="cf_sql_integer">
    AND mailbox_type = 'user'
</cfquery>
<cfif getDlgOwner.recordcount LT 1>
    <cfset session.m = 65>
    <cflocation url="view_mailboxes.cfm" addtoken="no">
</cfif>

<cfset dlgOwnerUser = LCase(Trim(getDlgOwner.username))>
<cfset session.delegatesTarget = dlgOwnerUser>

<!--- ====================================================================
     REBUILD
     ==================================================================== --->
<cfif action is "rebuild_mailbox_delegates">
    <cfset ownerUser = dlgOwnerUser>
    <cfinclude template="sync_mailbox_delegate_acl.cfm">
    <cfset session.m = dlgSyncOk ? 66 : 67>
    <cflocation url="view_mailboxes.cfm" addtoken="no">
</cfif>

<!--- ====================================================================
     SAVE
     ==================================================================== --->

<!--- Mailbox Sharing switch (Email Server > Settings). --->
<cfquery name="getDlgSharing" datasource="hermes">
    SELECT value2 FROM parameters2
    WHERE module = 'dovecot' AND parameter = 'sharing.enabled'
</cfquery>
<cfset dlgSharingEnabled = (getDlgSharing.recordcount GTE 1 AND getDlgSharing.value2 EQ "yes")>

<!--- Who may be a delegate: re-derived here, never trusted from the form.
     Any mailbox domain (#436): shared folders, Send As and the clean-up on
     mailbox delete all work on full addresses. --->
<cfquery name="getDlgCandidates" datasource="hermes">
    SELECT LOWER(username) AS username
    FROM mailboxes
    WHERE mailbox_type = 'user'
    AND active = 1
    AND LOWER(username) <> <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
</cfquery>
<cfset dlgCandidateList = ValueList(getDlgCandidates.username)>

<!--- Current state --->
<cfquery name="getDlgCurrent" datasource="hermes">
    SELECT LOWER(delegate_username) AS delegate_username, full_access, send_as
    FROM mailbox_delegates
    WHERE owner_username = <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
</cfquery>
<cfset dlgCurrent = {}>
<cfloop query="getDlgCurrent">
    <cfset dlgCurrent[getDlgCurrent.delegate_username] = {fa = Val(getDlgCurrent.full_access), sa = Val(getDlgCurrent.send_as)}>
</cfloop>

<!--- Submitted state. Unknown or ineligible addresses are dropped, the same
     way the Send As handler treats a stale modal. --->
<cfparam name="form.row_count" default="0">
<cfset dlgRowCount = Val(form.row_count)>
<cfif dlgRowCount GT 500><cfset dlgRowCount = 500></cfif>
<cfset dlgWanted = {}>
<cfloop from="1" to="#dlgRowCount#" index="dlgIdx">
    <cfif NOT StructKeyExists(form, "d_" & dlgIdx)><cfcontinue></cfif>
    <cfset dlgUser = LCase(Trim(form["d_" & dlgIdx]))>
    <cfif dlgUser EQ "" OR ListFindNoCase(dlgCandidateList, dlgUser) EQ 0><cfcontinue></cfif>
    <cfset dlgFa = (StructKeyExists(form, "fa_" & dlgIdx) AND form["fa_" & dlgIdx] EQ "1") ? 1 : 0>
    <cfset dlgSa = (StructKeyExists(form, "sa_" & dlgIdx) AND form["sa_" & dlgIdx] EQ "1") ? 1 : 0>
    <cfif dlgFa EQ 1 OR dlgSa EQ 1>
        <cfset dlgWanted[dlgUser] = {fa = dlgFa, sa = dlgSa}>
    </cfif>
</cfloop>

<!--- A NEW full-access grant needs Mailbox Sharing. Keeping an existing one
     while sharing is off is allowed, so the admin can still edit Send-As. --->
<cfif NOT dlgSharingEnabled>
    <cfloop collection="#dlgWanted#" item="dlgUser">
        <cfif dlgWanted[dlgUser].fa EQ 1
              AND NOT (StructKeyExists(dlgCurrent, dlgUser) AND dlgCurrent[dlgUser].fa EQ 1)>
            <cfset session.m = 64>
            <cflocation url="view_mailboxes.cfm" addtoken="no">
        </cfif>
    </cfloop>
</cfif>

<cfset dlgLostFullAccess = "">
<cfset dlgAclChanged = false>

<cftry>
    <!--- Removed delegates, and changes to existing ones --->
    <cfloop collection="#dlgCurrent#" item="dlgUser">
        <cfset dlgOld = dlgCurrent[dlgUser]>
        <cfset dlgNew = StructKeyExists(dlgWanted, dlgUser) ? dlgWanted[dlgUser] : {fa = 0, sa = 0}>

        <cfif dlgOld.fa EQ 1 AND dlgNew.fa EQ 0>
            <cfset dlgLostFullAccess = ListAppend(dlgLostFullAccess, dlgUser)>
            <cfset dlgAclChanged = true>
        </cfif>
        <cfif dlgOld.sa EQ 1 AND dlgNew.sa EQ 0>
            <cfquery datasource="hermes">
                DELETE FROM sender_login_maps
                WHERE sender     = <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
                AND   login_user = <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">
            </cfquery>
        </cfif>

        <cfif dlgNew.fa EQ 0 AND dlgNew.sa EQ 0>
            <cfquery datasource="hermes">
                DELETE FROM mailbox_delegates
                WHERE owner_username    = <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
                AND   delegate_username = <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">
            </cfquery>
        <cfelseif dlgNew.fa NEQ dlgOld.fa OR dlgNew.sa NEQ dlgOld.sa>
            <cfquery datasource="hermes">
                UPDATE mailbox_delegates
                SET full_access = <cfqueryparam value="#dlgNew.fa#" cfsqltype="cf_sql_tinyint">,
                    send_as     = <cfqueryparam value="#dlgNew.sa#" cfsqltype="cf_sql_tinyint">,
                    modified_at = NOW()
                WHERE owner_username    = <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
                AND   delegate_username = <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">
            </cfquery>
        </cfif>
    </cfloop>

    <!--- New delegates --->
    <cfloop collection="#dlgWanted#" item="dlgUser">
        <cfif NOT StructKeyExists(dlgCurrent, dlgUser)>
            <cfquery datasource="hermes">
                INSERT INTO mailbox_delegates (owner_username, delegate_username, full_access, send_as, created_at, modified_at)
                VALUES (
                  <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">,
                  <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">,
                  <cfqueryparam value="#dlgWanted[dlgUser].fa#" cfsqltype="cf_sql_tinyint">,
                  <cfqueryparam value="#dlgWanted[dlgUser].sa#" cfsqltype="cf_sql_tinyint">,
                  NOW(), NOW())
            </cfquery>
        </cfif>
        <cfif dlgWanted[dlgUser].fa EQ 1
              AND NOT (StructKeyExists(dlgCurrent, dlgUser) AND dlgCurrent[dlgUser].fa EQ 1)>
            <cfset dlgAclChanged = true>
        </cfif>
    </cfloop>

    <!--- Derived rows, asserted for every wanted delegate (idempotent), so a
         save also repairs a row lost elsewhere. --->
    <cfloop collection="#dlgWanted#" item="dlgUser">
        <cfif dlgWanted[dlgUser].fa EQ 1>
            <!--- Puts the owner's mailbox in the delegate's Shared/ namespace. --->
            <cfquery datasource="hermes">
                INSERT IGNORE INTO dovecot_acl_shared (from_user, to_user, dummy)
                VALUES (
                  <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">,
                  <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">,
                  '1')
            </cfquery>
        </cfif>
        <cfif dlgWanted[dlgUser].sa EQ 1>
            <cfquery datasource="hermes">
                INSERT IGNORE INTO sender_login_maps (sender, login_user)
                VALUES (
                  <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">,
                  <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">)
            </cfquery>
        </cfif>
    </cfloop>

    <!--- Lost full access: the namespace row goes only if the owner shares no
         folder with them from the portal either. --->
    <cfloop list="#dlgLostFullAccess#" index="dlgUser">
        <cfquery name="dlgRemainingShares" datasource="hermes">
            SELECT COUNT(*) AS cnt FROM user_folder_shares
            WHERE owner_username       = <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
            AND   shared_with_username = <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">
        </cfquery>
        <cfif Val(dlgRemainingShares.cnt) EQ 0>
            <cfquery datasource="hermes">
                DELETE FROM dovecot_acl_shared
                WHERE from_user = <cfqueryparam value="#dlgOwnerUser#" cfsqltype="cf_sql_varchar">
                AND   to_user   = <cfqueryparam value="#dlgUser#" cfsqltype="cf_sql_varchar">
            </cfquery>
        </cfif>
    </cfloop>

<cfcatch type="any">
    <cfset session.m = 65>
    <cflocation url="view_mailboxes.cfm" addtoken="no">
</cfcatch>
</cftry>

<!--- Files and subscriptions. The first call rewrites the ACLs and drops
     the first lost delegate's subscriptions; any further lost delegate
     needs its own unsubscribe pass. --->
<cfset dlgAllSynced = true>
<cfif dlgAclChanged>
    <cfif ListLen(dlgLostFullAccess) EQ 0>
        <cfset ownerUser = dlgOwnerUser>
        <cfinclude template="sync_mailbox_delegate_acl.cfm">
        <cfset dlgAllSynced = dlgSyncOk>
    <cfelse>
        <cfloop list="#dlgLostFullAccess#" index="dlgLostUser">
            <cfset ownerUser = dlgOwnerUser>
            <cfset delegateUnsubscribe = dlgLostUser>
            <cfinclude template="sync_mailbox_delegate_acl.cfm">
            <cfset dlgAllSynced = dlgAllSynced AND dlgSyncOk>
        </cfloop>
    </cfif>
</cfif>

<cfset session.delegatesCount = StructCount(dlgWanted)>
<!--- Saved, but the folder files were not written: a removed delegate may
     still have access on disk. Say so instead of "Delegates Updated". --->
<cfset session.m = dlgAllSynced ? 63 : 67>
<cflocation url="view_mailboxes.cfm" addtoken="no">
