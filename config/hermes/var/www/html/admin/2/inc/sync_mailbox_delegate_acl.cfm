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
SYNC MAILBOX DELEGATE ACL FILES (#427, Dovecot 2.4 vfile driver)

Rebuilds every dovecot-acl file of a PERSONAL mailbox from two sources:
  - mailbox_delegates (full_access = 1): one "user=<delegate> lrswtie" line
    in the root file and in every .Folder file, the way
    sync_shared_mailbox_acl_file.cfm does it for a shared mailbox.
  - user_folder_shares: folders the owner shared from the portal. Those
    files are rewritten afterwards by sync_user_folder_acl_file.cfm, which
    merges in the delegate lines, so neither source erases the other.

With no full-access delegates the files are removed rather than left
empty, and then the portal-shared folders get theirs back from the second
pass. A missing dovecot-acl gives the owner full rights and nobody else
anything, which is the state the mailbox had before any delegation.

Full-access delegates are subscribed to the owner's INBOX and every folder,
because Dovecot does not list a shared folder the member has not subscribed
to (see GitHub #344 and shared-mailboxes.md).

Required input:
  - ownerUser : owner's address (mailboxes.username, mailbox_type 'user')
Optional input:
  - delegateUnsubscribe : a delegate who has just lost full access. Their
        subscriptions under Shared/<owner> are removed, except folders the
        owner still shares with them from the portal.

Output:
  - dlgSyncOk : true only when the dovecot-acl files were written and
        checked. A caller that removed access must tell the admin when it
        is false: the DB no longer lists the delegate, but the files on disk
        may still give them access until Rebuild Access succeeds.
--->

<cfparam name="ownerUser" type="string">
<cfparam name="delegateUnsubscribe" default="">
<cfset dlgSyncOk = false>

<cfset dlgOwner      = LCase(Trim(ownerUser))>
<cfset dlgDomain     = ListLast(dlgOwner, "@")>
<cfset dlgLocal      = ListFirst(dlgOwner, "@")>
<cfset dlgMaildir    = "/srv/mail/" & dlgDomain & "/" & dlgLocal>
<cfset dlgAclFile    = dlgMaildir & "/dovecot-acl">

<!--- SECURITY: every address below is written into a bash script inside
     single quotes nested in a double-quoted sh -c string. Same rule as
     sync_user_folder_acl_file.cfm (GHSA-jcj6-qrjh-qp2m): refuse quotes,
     backticks, dollar signs, backslashes, spaces and control characters.
     Addresses come from the mailboxes table, so this should never trip. --->
<cfset dlgBadChars = "'""`$\ ">
<cfloop from="0" to="31" index="dlgCharCode">
    <cfset dlgBadChars = dlgBadChars & chr(dlgCharCode)>
</cfloop>
<cfset dlgBadChars = dlgBadChars & chr(127)>

<cfset dlgOwnerSafe = IsValid("email", dlgOwner) AND FindOneOf(dlgBadChars, dlgOwner) EQ 0>

<cfquery name="qDlgDelegates" datasource="hermes">
    SELECT delegate_username
    FROM mailbox_delegates
    WHERE owner_username = <cfqueryparam value="#dlgOwner#" cfsqltype="cf_sql_varchar">
    AND   full_access = 1
    ORDER BY delegate_username ASC
</cfquery>

<cfset dlgAclContent = "">
<cfset dlgSubscribeList = "">
<cfloop query="qDlgDelegates">
    <cfset dlgUser = LCase(Trim(qDlgDelegates.delegate_username))>
    <cfif IsValid("email", dlgUser) AND FindOneOf(dlgBadChars, dlgUser) EQ 0>
        <cfset dlgAclContent = dlgAclContent & "user=" & dlgUser & " lrswtie" & chr(10)>
        <cfset dlgSubscribeList = ListAppend(dlgSubscribeList, dlgUser, " ")>
    </cfif>
</cfloop>

<!--- Delegate losing access: only if they really no longer have it. --->
<cfset dlgUnsub = LCase(Trim(delegateUnsubscribe))>
<cfif dlgUnsub NEQ "" AND (ListFindNoCase(dlgSubscribeList, dlgUnsub, " ") GT 0
      OR NOT IsValid("email", dlgUnsub) OR FindOneOf(dlgBadChars, dlgUnsub) GT 0)>
    <cfset dlgUnsub = "">
</cfif>

<!--- Folders the owner still shares with that delegate from the portal keep
     their subscription. folder_path is IMAP form ("INBOX", "Work",
     "Projects/Alpha"); under the shared namespace INBOX is the bare prefix. --->
<cfset dlgKeepContent = "">
<cfif dlgUnsub NEQ "">
    <cfquery name="qDlgKeep" datasource="hermes">
        SELECT folder_path FROM user_folder_shares
        WHERE owner_username = <cfqueryparam value="#dlgOwner#" cfsqltype="cf_sql_varchar">
        AND   shared_with_username = <cfqueryparam value="#dlgUnsub#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <cfloop query="qDlgKeep">
        <cfset dlgKeepPath = Trim(qDlgKeep.folder_path)>
        <!--- Each path becomes a line of a quoted heredoc in the script
             below, so a line break would end it early. The portal cannot
             store one; skip any row that has one anyway. --->
        <cfif REFind("[\r\n]", dlgKeepPath) GT 0>
            <cfcontinue>
        </cfif>
        <cfif REFindNoCase("^INBOX/", dlgKeepPath) GT 0>
            <cfset dlgKeepPath = Mid(dlgKeepPath, 7, Len(dlgKeepPath))>
        </cfif>
        <cfif dlgKeepPath EQ "" OR dlgKeepPath EQ "INBOX">
            <cfset dlgKeepContent = dlgKeepContent & "Shared/" & dlgOwner & chr(10)>
        <cfelse>
            <cfset dlgKeepContent = dlgKeepContent & "Shared/" & dlgOwner & "/" & dlgKeepPath & chr(10)>
        </cfif>
    </cfloop>
</cfif>

<cfif dlgOwnerSafe>
<cfinclude template="generate_customtrans.cfm">
<cftry>
    <cfset dlgScriptPath = "/opt/hermes/tmp/" & customtrans3 & "_sync_delegate_acl.sh">

    <!--- Pass 1, inside the Dovecot container: write the root file from stdin
         and copy it into every .Folder (vfile does not inherit), or remove
         them all when there are no full-access delegates. A mailbox that
         has never received mail has no maildir yet; doveadm creates it with
         the right ownership instead of mkdir creating it as root.

         Pass 2: subscribe each full-access delegate to the owner's INBOX
         and folders. Maildir++ names nested folders .Parent.Child while the
         namespace separator is /, hence the translation.

         After pass 1, delete the owner's dovecot-acl-list and run
         doveadm acl recalc. The vfile backend keeps that file as an index of
         which folders carry ACLs, and IMAP LIST reads only the index. Dovecot
         updates it when rights change through IMAP or doveadm acl, never when
         the files are written directly as here, so a stale index hid every
         shared folder from LIST (Nextcloud Mail) while LSUB still showed
         them. A missing index is rebuilt from the files; recalc rebuilds it
         and refreshes the shared-mailbox dict.

         Before pass 1, create the owner's folders. Dovecot lists a new
         mailbox's standard folders (Sent, Trash, ...) but creates them on
         disk only on first use, so on a mailbox nobody has opened pass 1
         would cover INBOX alone and the folders would appear later without
         an ACL. Creating one that exists only fails, which is ignored.

         After pass 1, check what was written: every folder carries the root
         file, or (no full-access delegates) no file is left anywhere. Exit 3
         otherwise; set -e then stops the script before HERMES_DLG_ACL_OK, so
         the caller does not report a revocation that did not happen.

         Pass 3, on this side: drop a removed delegate's subscriptions under
         Shared/<owner>, apart from folders still shared with them from the
         portal. Both masks are given so Shared/<owner>x is never matched. --->
    <cfsavecontent variable="dlgScript"><cfoutput>#chr(35)#!/bin/bash
set -e
docker exec -i hermes_dovecot sh -c "
  if [ ! -d '#dlgMaildir#' ]; then
    doveadm mailbox create -u '#dlgOwner#' INBOX 2>/dev/null || true
  fi
  [ -d '#dlgMaildir#' ] || exit 0
  doveadm mailbox list -u '#dlgOwner#' 2>/dev/null | while IFS= read -r m ; do doveadm mailbox create -u '#dlgOwner#' \"\$m\" 2>/dev/null ; done
  cat > '#dlgAclFile#' || exit 3
  if [ -s '#dlgAclFile#' ]; then
    chown vmail:vmail '#dlgAclFile#'
    chmod 0660 '#dlgAclFile#'
    for d in '#dlgMaildir#'/.[A-Za-z]*/ ; do
      [ -d \"\$d\" ] || continue
      cp '#dlgAclFile#' \"\$d/dovecot-acl\"
      chown vmail:vmail \"\$d/dovecot-acl\"
      chmod 0660 \"\$d/dovecot-acl\"
    done
  else
    rm -f '#dlgAclFile#'
    for d in '#dlgMaildir#'/.[A-Za-z]*/ ; do
      [ -d \"\$d\" ] || continue
      rm -f \"\$d/dovecot-acl\"
    done
  fi
  if [ -s '#dlgAclFile#' ]; then
    for d in '#dlgMaildir#'/.[A-Za-z]*/ ; do
      [ -d \"\$d\" ] || continue
      cmp -s '#dlgAclFile#' \"\$d/dovecot-acl\" || exit 3
    done
  else
    [ ! -e '#dlgAclFile#' ] || exit 3
    for d in '#dlgMaildir#'/.[A-Za-z]*/ ; do
      [ -d \"\$d\" ] || continue
      [ ! -e \"\$d/dovecot-acl\" ] || exit 3
    done
  fi
  rm -f '#dlgMaildir#/dovecot-acl-list'
  doveadm acl recalc -u '#dlgOwner#' 2>/dev/null || true

  for u in #dlgSubscribeList# ; do
    doveadm mailbox subscribe -u \"\$u\" 'Shared/#dlgOwner#' 2>/dev/null || true
    for d in '#dlgMaildir#'/.[A-Za-z]*/ ; do
      [ -d \"\$d\" ] || continue
      f=\$(basename \"\$d\") ; f=\${f##.} ; f=\$(echo \"\$f\" | tr '.' '/')
      doveadm mailbox subscribe -u \"\$u\" \"Shared/#dlgOwner#/\$f\" 2>/dev/null || true
    done
  done
" <<'HERMES_DELEGATE_ACL_EOF'
#dlgAclContent#HERMES_DELEGATE_ACL_EOF
echo HERMES_DLG_ACL_OK
<cfif dlgUnsub NEQ "">
keep=$(cat <<'HERMES_DELEGATE_KEEP_EOF'
#dlgKeepContent#HERMES_DELEGATE_KEEP_EOF
)
docker exec hermes_dovecot doveadm mailbox list -s -u '#dlgUnsub#' 'Shared/#dlgOwner#' 'Shared/#dlgOwner#/*' 2>/dev/null | while IFS= read -r mb ; do
  [ -n "$mb" ] || continue
  printf '%s\n' "$keep" | grep -Fxq -- "$mb" && continue
  docker exec hermes_dovecot doveadm mailbox unsubscribe -u '#dlgUnsub#' "$mb" 2>/dev/null || true
done
</cfif>
exit 0
</cfoutput></cfsavecontent>

    <cffile action="write" file="#dlgScriptPath#" output="#dlgScript#" charset="utf-8" addnewline="no">
    <cfexecute name="/bin/chmod" arguments="+x #dlgScriptPath#" timeout="10" />
    <cfexecute name="#dlgScriptPath#"
        variable="dlgSyncResult"
        errorVariable="dlgSyncError"
        timeout="60" />

    <cftry><cffile action="delete" file="#dlgScriptPath#"><cfcatch type="any"></cfcatch></cftry>

    <!--- set -e stops the script before the marker if the container step
         exits non-zero (write or check failed, container down). --->
    <cfset dlgSyncOk = (Find("HERMES_DLG_ACL_OK", dlgSyncResult) GT 0)>

<cfcatch type="any">
    <!--- The DB rows stay correct; dlgSyncOk stays false so the caller can
         warn, and Rebuild Access retries. --->
</cfcatch>
</cftry>

<!--- Pass 4: portal-shared folders get their merged file back. Each call
     rewrites one folder's file from user_folder_shares plus the delegate
     lines, so this must run after pass 1. --->
<cfquery name="qDlgFolderShares" datasource="hermes">
    SELECT DISTINCT folder_path FROM user_folder_shares
    WHERE owner_username = <cfqueryparam value="#dlgOwner#" cfsqltype="cf_sql_varchar">
</cfquery>
<cfloop query="qDlgFolderShares">
    <cfset folderPath = qDlgFolderShares.folder_path>
    <cftry>
        <cfinclude template="sync_user_folder_acl_file.cfm">
    <cfcatch type="any"></cfcatch>
    </cftry>
</cfloop>
</cfif>

<cfset delegateUnsubscribe = "">
