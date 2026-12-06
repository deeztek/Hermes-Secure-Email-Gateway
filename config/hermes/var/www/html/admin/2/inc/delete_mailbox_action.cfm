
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
DELETE MAILBOX ACTION HANDLER
Removes a mailbox user from all systems:
1. Ciphermail (CLITool --delete-user + cert/keystore cleanup)
2. LDAP (remove from mailbox groups + delete user entry)
3. Cancel pending password reset requests
4. recipients table + related tables (wblist, mailaddr, recipients_temp)
5. user_settings table
6. recipient_certificates + files
7. recipient_keystores + PGP keys
8. cert_generation_queue (pending jobs)
9. mailboxes table (Dovecot userdb)
--->

<!--- VALIDATE MAILBOX ID --->
<cfif NOT StructKeyExists(form, "delete_mailbox_id") OR NOT IsNumeric(form.delete_mailbox_id)>
    <cfset session.m = 20>
    <cflocation url="view_mailboxes.cfm" addtoken="no">
</cfif>

<!--- GET MAILBOX DETAILS --->
<cfquery name="getMailbox" datasource="hermes">
    SELECT m.id, m.username, m.domain_id, m.name
    FROM mailboxes m
    WHERE m.id = <cfqueryparam value="#form.delete_mailbox_id#" cfsqltype="cf_sql_integer">
</cfquery>

<cfif getMailbox.recordcount LT 1>
    <cfset session.m = 21>
    <cflocation url="view_mailboxes.cfm" addtoken="no">
</cfif>

<cfset recipient = getMailbox.username>

<!--- #290. Two outcomes, chosen in the dialog.

     "delete"  everything goes, including the messages.
     "shared"  the person's login goes and the mailbox stays, as a shared
               mailbox at the same address, keeping every message and carrying
               on receiving mail. Members are assigned afterwards from Shared
               Mailboxes.

     This replaces a checkbox that kept the messages by not deleting the
     maildir, while deleting the mailboxes row, the LDAP account, the recipient
     and user_settings. That left a directory on disk with nothing referencing
     it anywhere. Keeping someone's mail when they leave is reasonable; leaving
     it somewhere nobody can reach is not. --->
<cfparam name="form.delete_disposition" default="delete">
<cfset convertToShared = (form.delete_disposition EQ "shared")>

<!--- The recipient survives a conversion. On a hybrid domain it is what makes
     Postfix accept the address at RCPT TO, and it carries the lmtp override
     that delivers it locally; on a mailbox domain it is harmless. --->
<cfset keepRecipientRow = convertToShared>

<!--- GET RECIPIENT ID FROM RECIPIENTS TABLE --->
<cfquery name="getRecipientId" datasource="hermes">
    SELECT id FROM recipients WHERE recipient = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfset delete_id = "">
<cfif getRecipientId.recordcount GTE 1>
    <cfset delete_id = getRecipientId.id>
</cfif>

<!--- 1. REMOVE FROM LDAP MAILBOX GROUPS FIRST --->
<!--- Must run BEFORE delete_internal_recipients.cfm because that include
     calls ldap_delete_user_relay.cfm (which removes from relay groups).
     We remove from mailbox groups here; the relay removal inside
     delete_internal_recipients.cfm will get "No such object" (harmless). --->
<cfquery name="getLdapUsernameForMailbox" datasource="hermes">
    SELECT ldap_username FROM user_settings WHERE email = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif getLdapUsernameForMailbox.recordcount GTE 1 AND getLdapUsernameForMailbox.ldap_username NEQ "">
    <cftry>
        <cfset ldapUsername = getLdapUsernameForMailbox.ldap_username>
        <!--- Remove from cn=mailboxes group (ldap_delete_user_mailbox.cfm also
             deletes the user entry, but delete_internal_recipients.cfm will
             attempt it again via relay - "No such object" is handled gracefully) --->
        <cfinclude template="generate_customtrans.cfm">
        <cffile action="read" file="/opt/hermes/templates/ldap_removeusergroup_mailbox.ldif" variable="ldapRemoveGroupTemplate">
        <cfset ldapRemoveLdif = REReplace(ldapRemoveGroupTemplate, "THE_USERNAME", ldapUsername, "ALL")>
        <cffile action="write"
            file="/opt/hermes/tmp/#customtrans3#_removeusergroup_mailbox.ldif"
            output="#ldapRemoveLdif#"
            addNewLine="no">
        <cfexecute name="/usr/local/bin/docker"
            arguments="exec hermes_ldap ldapmodify -Y EXTERNAL -H ldapi://%2Fvar%2Frun%2Fslapd%2Fldapi -c -f /opt/hermes/tmp/#customtrans3#_removeusergroup_mailbox.ldif"
            variable="ldapResult"
            errorVariable="ldapError"
            timeout="60">
        </cfexecute>
        <cfset fileToDelete = "/opt/hermes/tmp/#customtrans3#_removeusergroup_mailbox.ldif">
        <cfif fileExists(fileToDelete)>
            <cffile action="delete" file="#fileToDelete#">
        </cfif>

        <!--- Also remove from cn=nextcloud group (idempotent - the include
             handles "No such object" / "No such attribute" gracefully if
             the user wasn't in the group). --->
        <cftry>
            <cfinclude template="ldap_remove_user_groups_nextcloud.cfm">
        <cfcatch type="any"></cfcatch>
        </cftry>
    <cfcatch type="any">
        <!--- Mailbox group removal is non-critical - continue with deletion --->
    </cfcatch>
    </cftry>
</cfif>

<!--- 2. CIPHERMAIL + CERTS + KEYSTORES + LDAP USER DELETE + DB CLEANUP --->
<!--- Reuse the relay recipient delete include which handles:
     - Ciphermail CLITool --delete-user
     - Cert/keystore cleanup from djigzo DB
     - LDAP user delete (via ldap_delete_user_relay.cfm - will remove
       from relay groups if applicable, then delete user entry)
     - Cancel password reset requests
     - DELETE from recipients, recipients_temp, wblist, user_settings, mailaddr
     - DELETE cert files + PGP keystores --->
<cfif delete_id NEQ "">
    <cfinclude template="delete_internal_recipients.cfm">
<cfelse>
    <!--- No recipient row - still need basic cleanup --->
    <cfif getLdapUsernameForMailbox.recordcount GTE 1 AND getLdapUsernameForMailbox.ldap_username NEQ "">
        <cftry>
            <cfset ldapUsername = getLdapUsernameForMailbox.ldap_username>
            <cfinclude template="ldap_delete_user_mailbox.cfm">
        <cfcatch type="any">
            <!--- LDAP cleanup is non-critical --->
        </cfcatch>
        </cftry>
    </cfif>

    <cfquery datasource="hermes">
        UPDATE password_reset_requests
        SET status = 'cancelled', completed_at = NOW(), completed_by = 'system'
        WHERE email = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
        AND status = 'pending'
    </cfquery>

    <cfquery datasource="hermes">
        DELETE FROM user_settings WHERE email = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
    </cfquery>
</cfif>

<!--- 2. CANCEL PENDING CERT GENERATION JOBS --->
<cfif delete_id NEQ "">
    <cfquery datasource="hermes">
        DELETE FROM cert_generation_queue
        WHERE recipient_id = <cfqueryparam value="#delete_id#" cfsqltype="cf_sql_integer">
        AND status = 'pending'
    </cfquery>
</cfif>

<!--- 3. DELETE SENDER LOGIN MAPS (own address + any aliases) --->
<cfquery datasource="hermes">
    DELETE FROM sender_login_maps
    WHERE login_user = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- 3b. CLEAN UP SHARED MAILBOX MEMBERSHIP.
     If the deleted user had rights on any shared mailboxes, remove
     their permission rows, the shared-namespace listing rows, and
     dead 2.3-era dovecot_acl rows — then regenerate each affected
     shared mailbox's vfile dovecot-acl file so the deleted user's
     line is removed from disk. Without this the UI would keep
     showing the deleted user as a member and a recreated user with
     the same email would silently inherit the old rights. --->
<cfquery name="getSharesToResync" datasource="hermes">
    SELECT DISTINCT sm.address
    FROM shared_mailbox_permissions smp
    INNER JOIN shared_mailboxes sm ON sm.id = smp.shared_mailbox_id
    WHERE smp.username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfquery datasource="hermes">
    DELETE FROM shared_mailbox_permissions
    WHERE username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfquery datasource="hermes">
    DELETE FROM dovecot_acl_shared
    WHERE to_user = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfquery datasource="hermes">
    DELETE FROM dovecot_acl
    WHERE username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfloop query="getSharesToResync">
    <cfset sharedAddress = getSharesToResync.address>
    <cftry>
        <cfinclude template="sync_shared_mailbox_acl_file.cfm">
    <cfcatch type="any">
        <!--- Per-mailbox sync failure is non-fatal; DB state is correct --->
    </cfcatch>
    </cftry>
</cfloop>

<!--- 3c. CLEAN UP USER FOLDER SHARES (distinct from shared_mailboxes).
     The user_folder_shares table is the canonical source for the
     /users/2/view_shared_folders.cfm UI. Step 3b above handled the
     dovecot_acl side broadly (recipient-side deletes) but NEVER
     touched user_folder_shares — so a re-created mailbox at the same
     email would still show ghost shares pointing at the deleted user.
     Also plugs two owner-side gaps step 3b didn't cover: dovecot_acl
     rows on folders OWNED by the deleted user, and dovecot_acl_shared
     rows where the deleted user was the from_user. Finally rebuilds
     each surviving owner's per-folder vfile dovecot-acl so the
     deleted user is removed from disk too. --->

<!--- Capture (owner, folder) pairs of shares TO the deleted user so
     we can rebuild those vfiles after the share rows are gone. --->
<cfquery name="getUserFolderSharesAsRecipient" datasource="hermes">
    SELECT DISTINCT owner_username, folder_path
    FROM user_folder_shares
    WHERE shared_with_username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- Delete share rows where deleted user was RECIPIENT — fixes the
     screenshot bug where the owner's UI kept showing a share to a
     long-gone user. --->
<cfquery datasource="hermes">
    DELETE FROM user_folder_shares
    WHERE shared_with_username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- Delete share rows where deleted user was OWNER. Their maildir is
     about to be wiped (step 6), but the share rows would have lingered
     and the recipient's UI would have kept listing a ghost owner. --->
<cfquery datasource="hermes">
    DELETE FROM user_folder_shares
    WHERE owner_username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- Mirror of step 3b's to_user delete: drop dovecot_acl_shared rows
     where the deleted user was the FROM side. --->
<cfquery datasource="hermes">
    DELETE FROM dovecot_acl_shared
    WHERE from_user = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- Drop dovecot_acl rows on folders OWNED by the deleted user.
     Step 3b's WHERE username=recipient deleted rows where the deleted
     user was the recipient of an ACL grant; this catches the mirror
     case (rows whose mailbox identifier starts with "<deleted-user>/"). --->
<cfquery datasource="hermes">
    DELETE FROM dovecot_acl
    WHERE mailbox LIKE <cfqueryparam value="#recipient#/%" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- Resync each surviving owner's vfile so the deleted user's line is
     removed from /srv/mail/.../dovecot-acl. Must run AFTER the
     user_folder_shares deletes above — sync_user_folder_acl_file.cfm
     rebuilds the file from the current table state. --->
<cfloop query="getUserFolderSharesAsRecipient">
    <cfset ownerUser  = getUserFolderSharesAsRecipient.owner_username>
    <cfset folderPath = getUserFolderSharesAsRecipient.folder_path>
    <cftry>
        <cfinclude template="sync_user_folder_acl_file.cfm">
    <cfcatch type="any">
        <!--- Per-folder sync failure is non-fatal; DB state is correct --->
    </cfcatch>
    </cftry>
</cfloop>

<!--- 3d. MAILBOX DELEGATES (#427), both directions.

     As a DELEGATE of other mailboxes: drop those rows and rewrite each
     owner's ACL files so this address's line goes. Its Send-As rows went
     with step 3 (login_user) and its Shared/ namespace rows with 3b.

     As an OWNER: on a delete, the delegates' Send-As rows for this address
     go, and full-access delegates are unsubscribed from Shared/<this>
     while the maildir still exists (step 6 removes it), so their clients
     do not keep a folder that no longer opens. On a conversion the
     delegates become members of the new shared mailbox in step 7, so
     their rows are only captured here. --->
<cfquery name="getDelegatedOwners" datasource="hermes">
    SELECT owner_username FROM mailbox_delegates
    WHERE delegate_username = <cfqueryparam value="#LCase(recipient)#" cfsqltype="cf_sql_varchar">
    AND full_access = 1
</cfquery>
<cfquery datasource="hermes">
    DELETE FROM mailbox_delegates
    WHERE delegate_username = <cfqueryparam value="#LCase(recipient)#" cfsqltype="cf_sql_varchar">
</cfquery>
<cfloop query="getDelegatedOwners">
    <cfset ownerUser = getDelegatedOwners.owner_username>
    <cftry>
        <cfinclude template="sync_mailbox_delegate_acl.cfm">
    <cfcatch type="any"></cfcatch>
    </cftry>
</cfloop>

<cfquery name="getOwnDelegates" datasource="hermes">
    SELECT d.delegate_username, d.full_access, d.send_as, m.id AS delegate_mailbox_id
    FROM mailbox_delegates d
    INNER JOIN mailboxes m ON m.username = d.delegate_username AND m.mailbox_type = 'user'
    WHERE d.owner_username = <cfqueryparam value="#LCase(recipient)#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif NOT convertToShared>
    <cfquery datasource="hermes">
        DELETE FROM sender_login_maps
        WHERE sender = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <cfquery datasource="hermes">
        DELETE FROM mailbox_delegates
        WHERE owner_username = <cfqueryparam value="#LCase(recipient)#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <!--- With the rows gone the sync removes the ACL files and, per call,
         unsubscribes one former delegate. --->
    <cfloop query="getOwnDelegates">
        <cfif getOwnDelegates.full_access EQ 1>
            <cfset ownerUser = recipient>
            <cfset delegateUnsubscribe = getOwnDelegates.delegate_username>
            <cftry>
                <cfinclude template="sync_mailbox_delegate_acl.cfm">
            <cfcatch type="any"></cfcatch>
            </cftry>
        </cfif>
    </cfloop>
</cfif>

<!--- 4. DELETE MAILBOX ALIASES pointing to this mailbox.

     Skipped on a conversion. These deliver INTO the mailbox, and a shared
     mailbox is the same mailbox at the same address still receiving mail, so
     an alias pointing at it goes on working. Deleting them would quietly break
     every address that forwarded to the person whose mail everyone was trying
     to keep. --->
<cfif NOT convertToShared>
    <cfquery datasource="hermes">
        DELETE FROM mailbox_aliases
        WHERE delivers_to = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
    </cfquery>
</cfif>

<!--- 4a. THE CATCH-ALL EXEMPTION a relay-recipient conversion created
     (virtual_recipients, system = '3'), the same row Revert to Relay
     Recipient removes. Left behind, it blocked re-adding the address (Add
     Mailbox treats any virtual_recipients row as a duplicate) and kept the
     address out of the domain catch-all. system = '3' is only ever written by
     the conversion, so an entry made by hand is never touched. Kept on a
     conversion to shared: the address still receives here. --->
<cfif NOT convertToShared>
    <cfquery datasource="hermes">
        DELETE FROM virtual_recipients
         WHERE LOWER(virtual_address) = <cfqueryparam value="#LCase(recipient)#" cfsqltype="cf_sql_varchar">
           AND system = '3'
    </cfquery>
</cfif>

<!--- 4b. DELETE BCC MAP ENTRIES referencing this mailbox (as watched address
     OR as BCC destination). Postfix reads bcc_maps via MySQL lookup tables
     (mysql-*-bcc-maps.cf) so no postmap regeneration is required - lookups
     hit the live DB on every message.

     Also skipped on a conversion, for the same reason: the address still
     exists and still receives, so a rule watching it or copying to it is still
     meaningful. --->
<cfif NOT convertToShared>
    <cfquery datasource="hermes">
        DELETE FROM bcc_maps
        WHERE address = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
           OR bcc_to  = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
    </cfquery>
</cfif>

<!--- 4c. INVALIDATE USER SESSIONS (force immediate logout) --->
<cftry>
    <cfset targetSessionUser = recipient>
    <cfinclude template="invalidate_user_sessions.cfm">
<cfcatch type="any"></cfcatch>
</cftry>

<!--- 4d. DELETE NEXTCLOUD USER ACCOUNT.
     occ user:delete removes everything: mail accounts, app passwords,
     files, calendar, contacts — no need for separate cleanup steps. --->
<cftry>
    <cfexecute name="/usr/local/bin/docker"
        arguments="exec -u www-data hermes_nextcloud php /var/www/html/occ user:delete #recipient#"
        variable="ncUserDeleteResult"
        errorVariable="ncUserDeleteError"
        timeout="30" />
<cfcatch type="any">
    <!--- Non-fatal: user may not exist in NC --->
</cfcatch>
</cftry>

<!--- 4g. DELETE VACATION AUTO-REPLY config (one row per user) --->
<cfquery datasource="hermes">
    DELETE FROM user_vacation
    WHERE username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- 4h. DELETE APP PASSWORDS (#197 Phase 1).
     Hard-delete all rows (active + revoked) so a re-created mailbox at
     the same email cannot silently inherit any prior credentials. NC's
     oc_authtoken side is wiped by `occ user:delete` in step 4d. --->
<cfquery datasource="hermes">
    DELETE FROM app_passwords
    WHERE username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- 5. DELETE USER SIEVE RULES + ON-DISK SCRIPT FILES.
     ON DELETE CASCADE on sieve_rule_conditions/sieve_rule_actions handles
     the child rows automatically when the parent sieve_rules row is deleted. --->
<cfquery datasource="hermes">
    DELETE FROM sieve_rules
    WHERE scope = 'user'
    AND username = <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<cftry>
    <cfset sieveSrcFile = "/mnt/data/sieve/users/" & recipient & ".sieve">
    <cfset sieveBinFile = "/mnt/data/sieve/users/" & recipient & ".svbin">
    <cfif FileExists(sieveSrcFile)>
        <cffile action="delete" file="#sieveSrcFile#">
    </cfif>
    <cfif FileExists(sieveBinFile)>
        <cffile action="delete" file="#sieveBinFile#">
    </cfif>
<cfcatch type="any">
    <!--- File cleanup is non-critical --->
</cfcatch>
</cftry>

<!--- 6. DELETE MAILDIR FILES from Dovecot container.
     Maildir path: /srv/mail/<domain>/<localpart>/
     Uses docker exec since commandbox has the vmail volume read-only. --->
<!--- Kept in full on a conversion: the messages are the entire point of
     converting rather than deleting. --->
<cfif NOT convertToShared>
    <cftry>
        <cfset mailDomain = ListLast(recipient, "@")>
        <cfset mailLocal = ListFirst(recipient, "@")>
        <cfset mailDirPath = "/srv/mail/" & mailDomain & "/" & mailLocal>
        <cfexecute name="/usr/local/bin/docker"
            arguments="exec hermes_dovecot rm -rf #mailDirPath#"
            variable="rmResult"
            errorVariable="rmError"
            timeout="30" />
    <cfcatch type="any">
        <!--- Maildir deletion is non-critical --->
    </cfcatch>
    </cftry>
</cfif>

<!--- 7. THE MAILBOX ROW ITSELF.

     On a conversion the row stays and changes type, which is all a shared
     mailbox is. Dovecot's userdb does not filter on mailbox_type, so the
     address keeps resolving and keeps receiving without any routing change.
     nextcloud_enabled is cleared to match how shared_mailbox_actions.cfm
     builds one: a shared mailbox has no person behind it to give file access
     to. --->
<cfif convertToShared>
    <cfquery datasource="hermes">
        UPDATE mailboxes
           SET mailbox_type      = 'shared',
               nextcloud_enabled = 0,
               modified          = NOW()
         WHERE id = <cfqueryparam value="#getMailbox.id#" cfsqltype="cf_sql_integer">
    </cfquery>

    <cfquery name="existingShared" datasource="hermes">
        SELECT COUNT(*) AS n FROM shared_mailboxes
         WHERE mailbox_id = <cfqueryparam value="#getMailbox.id#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfif Val(existingShared.n) LT 1>
        <cfquery datasource="hermes">
            INSERT INTO shared_mailboxes
              (mailbox_id, address, display_name, domain_id, auto_subscribe, created_at, modified_at)
            VALUES (
              <cfqueryparam value="#getMailbox.id#" cfsqltype="cf_sql_integer">,
              <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">,
              <cfqueryparam value="#getMailbox.name#" cfsqltype="cf_sql_varchar">,
              <cfqueryparam value="#getMailbox.domain_id#" cfsqltype="cf_sql_integer">,
              1, NOW(), NOW())
        </cfquery>
    </cfif>

    <!--- Delegates become members (#427). Full Access maps to read, write,
         delete and insert, the rights a delegate already had; Send As keeps
         its existing sender_login_maps row, which step 3 left alone because
         it is keyed on the delegate's login. The shared namespace rows for
         this address went in step 3c and are put back for full-access
         members. The sync below writes their ACLs and subscriptions. --->
    <cfquery name="getNewShared" datasource="hermes">
        SELECT id FROM shared_mailboxes
         WHERE mailbox_id = <cfqueryparam value="#getMailbox.id#" cfsqltype="cf_sql_integer">
         LIMIT 1
    </cfquery>
    <cfset session.sharedConvertedMembers = 0>
    <cfif getNewShared.recordcount GTE 1>
        <cfloop query="getOwnDelegates">
            <cfset dlgFull = (getOwnDelegates.full_access EQ 1) ? 1 : 0>
            <cfquery name="dlgPermExists" datasource="hermes">
                SELECT id FROM shared_mailbox_permissions
                 WHERE shared_mailbox_id = <cfqueryparam value="#getNewShared.id#" cfsqltype="cf_sql_integer">
                   AND user_mailbox_id   = <cfqueryparam value="#getOwnDelegates.delegate_mailbox_id#" cfsqltype="cf_sql_integer">
            </cfquery>
            <cfif dlgPermExists.recordcount EQ 0>
                <cfquery datasource="hermes">
                    INSERT INTO shared_mailbox_permissions
                      (shared_mailbox_id, user_mailbox_id, username, can_read, can_write, can_delete, can_insert, can_post, can_admin, send_as, created_at)
                    VALUES (
                      <cfqueryparam value="#getNewShared.id#" cfsqltype="cf_sql_integer">,
                      <cfqueryparam value="#getOwnDelegates.delegate_mailbox_id#" cfsqltype="cf_sql_integer">,
                      <cfqueryparam value="#getOwnDelegates.delegate_username#" cfsqltype="cf_sql_varchar">,
                      <cfqueryparam value="#dlgFull#" cfsqltype="cf_sql_tinyint">,
                      <cfqueryparam value="#dlgFull#" cfsqltype="cf_sql_tinyint">,
                      <cfqueryparam value="#dlgFull#" cfsqltype="cf_sql_tinyint">,
                      <cfqueryparam value="#dlgFull#" cfsqltype="cf_sql_tinyint">,
                      0, 0,
                      <cfqueryparam value="#getOwnDelegates.send_as#" cfsqltype="cf_sql_tinyint">,
                      NOW())
                </cfquery>
            </cfif>
            <cfif dlgFull EQ 1>
                <cfquery datasource="hermes">
                    INSERT IGNORE INTO dovecot_acl_shared (from_user, to_user, dummy)
                    VALUES (<cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">,
                            <cfqueryparam value="#getOwnDelegates.delegate_username#" cfsqltype="cf_sql_varchar">,
                            '')
                </cfquery>
            </cfif>
            <cfset session.sharedConvertedMembers = session.sharedConvertedMembers + 1>
        </cfloop>
    </cfif>
    <cfquery datasource="hermes">
        DELETE FROM mailbox_delegates
        WHERE owner_username = <cfqueryparam value="#LCase(recipient)#" cfsqltype="cf_sql_varchar">
    </cfquery>

    <!--- The address has to remain a valid sender, the same entry
         shared_mailbox_actions.cfm creates. Its login_user rows were removed
         with the rest of the person's access above; members granted send-as
         later get their own. --->
    <cfquery datasource="hermes">
        INSERT IGNORE INTO sender_login_maps (sender, login_user)
        VALUES (<cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">,
                <cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">)
    </cfquery>

    <!--- sharedAddress was never set here, so this sync either threw (and was
         swallowed) or rebuilt whichever shared mailbox step 3b's loop left in
         the variable. Harmless while a converted mailbox started with no
         members; not once delegates carry over (#427). --->
    <cfset sharedAddress = recipient>
    <cftry>
        <cfinclude template="sync_shared_mailbox_acl_file.cfm">
    <cfcatch type="any"></cfcatch>
    </cftry>
<cfelse>
    <cfquery datasource="hermes">
        DELETE FROM mailboxes WHERE id = <cfqueryparam value="#getMailbox.id#" cfsqltype="cf_sql_integer">
    </cfquery>
</cfif>

<!--- #226 Phase 2B: drop the deleted mailbox from signature_by_sender
     and sender_data.json so the milter no longer carries a stale
     reference. Soft-fail; deletion shouldn't block on body milter
     state. --->
<cftry>
    <cfset signatureRegenSilent = true>
    <cfinclude template="signature_regen_map.cfm">
<cfcatch type="any"></cfcatch>
</cftry>

<!--- Forwarding (#411): this mailbox's own setting, and other users'
     forwards to it unless the address keeps receiving as a shared mailbox.
     After the mailbox row, so the regenerated scripts no longer see it. --->
<cfset fwdCleanupAddress = recipient>
<cfset fwdCleanupInbound = NOT convertToShared>
<cfinclude template="forwarding_cleanup.cfm">

<!--- SUCCESS --->
<cfset session.m = convertToShared ? 62 : 3>
<cfif convertToShared><cfset session.sharedConvertedAddr = recipient></cfif>
<cflocation url="view_mailboxes.cfm" addtoken="no">
