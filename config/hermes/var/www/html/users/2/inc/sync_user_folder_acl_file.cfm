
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
SYNC USER FOLDER ACL FILE (Dovecot 2.4 vfile driver)

Rebuilds the per-folder /srv/mail/<domain>/<local>/<.subfolder>/dovecot-acl
file from the authoritative user_folder_shares table. Parallel to
admin/2/inc/sync_shared_mailbox_acl_file.cfm but targeting a SUBFOLDER's
Maildir path rather than the mailbox root.

Required inputs:
  - ownerUser : owner's email (full address, e.g. "user@domain.tld")
  - folderPath : folder path in IMAP form (e.g. "Work" or "Projects/Alpha").
                 Leading "INBOX/" is tolerated and stripped.

Maildir path conversion:
  - IMAP separator is "/" (inbox namespace). Maildir subdirs use "."
    prefixed and "." between levels.
  - "Work"             -> .Work
  - "Projects/Alpha"   -> .Projects.Alpha
  - "INBOX/Work"       -> .Work (leading INBOX/ stripped)
  - "INBOX" or ""      -> "" (root Maildir; ACL applies to INBOX itself)

vfile rights (RFC 4314 single-letter concatenated):
  can_read   -> lrs   (lookup, read, write-seen)
  can_write  -> wti   (write, write-deleted, insert — NB user_folder_shares
                       ties can_insert to can_write via the action handler)
  can_delete -> e     (expunge)

Non-fatal on failure: DB state is source of truth; next share/unshare on
the same folder retries the sync.
--->

<cfparam name="ownerUser"  type="string">
<cfparam name="folderPath" type="string">

<cfset aclOwnerDomain = LCase(ListLast(ownerUser, "@"))>
<cfset aclOwnerLocal  = LCase(ListFirst(ownerUser, "@"))>
<cfset aclMaildirRoot = "/srv/mail/" & aclOwnerDomain & "/" & aclOwnerLocal>

<!--- Convert IMAP folder path to Maildir subdir. Trim any leading slash
     and strip INBOX/ prefix. If what's left is "INBOX" or empty, the
     target is the Maildir root itself (INBOX). --->
<cfset aclFolderNormalized = Trim(folderPath)>
<cfif Left(aclFolderNormalized, 1) EQ "/">
    <cfset aclFolderNormalized = Mid(aclFolderNormalized, 2, Len(aclFolderNormalized))>
</cfif>
<cfif REFindNoCase("^INBOX/", aclFolderNormalized) GT 0>
    <cfset aclFolderNormalized = Mid(aclFolderNormalized, 7, Len(aclFolderNormalized))>
</cfif>

<cfif aclFolderNormalized EQ "" OR aclFolderNormalized EQ "INBOX">
    <cfset aclMaildirSubdir = "">
<cfelse>
    <cfset aclMaildirSubdir = "." & Replace(aclFolderNormalized, "/", ".", "ALL")>
</cfif>

<cfif aclMaildirSubdir EQ "">
    <cfset aclMailDirPath = aclMaildirRoot>
<cfelse>
    <cfset aclMailDirPath = aclMaildirRoot & "/" & aclMaildirSubdir>
</cfif>
<cfset aclFilePath = aclMailDirPath & "/dovecot-acl">

<!--- SECURITY (GHSA-jcj6-qrjh-qp2m): the path is written into a bash script
     inside double quotes and a nested sh -c single-quoted string. Refuse any
     path containing a quote, backtick, dollar sign, backslash or control
     character, so a folder name can never break out and run commands. The
     check sits here, not only in the caller, so every caller is covered. --->
<cfset aclBadChars = "'""`$\">
<cfloop from="0" to="31" index="aclCharCode">
    <cfset aclBadChars = aclBadChars & chr(aclCharCode)>
</cfloop>
<cfset aclBadChars = aclBadChars & chr(127)>
<cfset aclPathSafe = (FindOneOf(aclBadChars, aclMailDirPath) EQ 0)>

<!--- Pull all shares of THIS folder from the source of truth. --->
<cfquery name="qUserAclPerms" datasource="hermes">
    SELECT shared_with_username, can_read, can_write, can_delete, can_insert
    FROM user_folder_shares
    WHERE owner_username = <cfqueryparam value="#ownerUser#"  cfsqltype="cf_sql_varchar">
    AND   folder_path    = <cfqueryparam value="#folderPath#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- Mailbox delegates (#427). An owner's full-access delegates hold
     lrswtie on EVERY folder, and this include rewrites the whole file, so
     they are written here too; otherwise sharing or unsharing one folder
     from the portal would silently revoke a delegate's access to it. A
     delegate who also has a folder share gets the delegate line only:
     lrswtie is already a superset of every folder-share right. --->
<cfquery name="qUserAclDelegates" datasource="hermes">
    SELECT delegate_username
    FROM mailbox_delegates
    WHERE owner_username = <cfqueryparam value="#ownerUser#" cfsqltype="cf_sql_varchar">
    AND   full_access = 1
    ORDER BY delegate_username ASC
</cfquery>

<cfset aclFileContent = "">
<cfset aclDelegateList = "">
<cfloop query="qUserAclDelegates">
    <cfset aclDelegateList = ListAppend(aclDelegateList, LCase(Trim(qUserAclDelegates.delegate_username)))>
    <cfset aclFileContent = aclFileContent & "user=" & qUserAclDelegates.delegate_username & " lrswtie" & chr(10)>
</cfloop>
<cfloop query="qUserAclPerms">
    <cfif ListFindNoCase(aclDelegateList, LCase(Trim(qUserAclPerms.shared_with_username))) GT 0>
        <cfcontinue>
    </cfif>
    <cfset userRights = "">
    <cfif qUserAclPerms.can_read EQ 1>
        <cfset userRights = userRights & "lrs">
    </cfif>
    <cfif qUserAclPerms.can_write EQ 1>
        <cfset userRights = userRights & "wt">
    </cfif>
    <cfif qUserAclPerms.can_insert EQ 1>
        <cfset userRights = userRights & "i">
    </cfif>
    <cfif qUserAclPerms.can_delete EQ 1>
        <cfset userRights = userRights & "e">
    </cfif>
    <cfif Len(userRights) GT 0>
        <cfset aclFileContent = aclFileContent & "user=" & qUserAclPerms.shared_with_username & " " & userRights & chr(10)>
    </cfif>
</cfloop>

<cfinclude template="generate_customtrans.cfm">

<cfif aclPathSafe>
<cftry>
    <cfset aclScriptPath = "/opt/hermes/tmp/" & customtrans3 & "_sync_user_folder_acl.sh">

    <!--- After writing the file, delete the owner's dovecot-acl-list and run
         doveadm acl recalc. The vfile backend keeps that file as an index of
         which folders carry ACLs, and IMAP LIST reads only the index; Dovecot
         never updates it when the files are written directly as here, so a
         stale index hid shared folders from LIST (Nextcloud Mail) while LSUB
         still showed them. A missing index is rebuilt from the files. --->
    <cfsavecontent variable="aclScript"><cfoutput>#chr(35)#!/bin/bash
set -e
docker exec -i hermes_dovecot sh -c "mkdir -p '#aclMailDirPath#' && cat > '#aclFilePath#' && chown vmail:vmail '#aclFilePath#' && chmod 0660 '#aclFilePath#' && rm -f '#aclMaildirRoot#/dovecot-acl-list' && { doveadm acl recalc -u '#aclOwnerLocal#@#aclOwnerDomain#' 2>/dev/null || true; }" <<'HERMES_USER_ACL_EOF'
#aclFileContent#HERMES_USER_ACL_EOF
</cfoutput></cfsavecontent>

    <cffile action="write" file="#aclScriptPath#" output="#aclScript#" charset="utf-8" addnewline="no">
    <cfexecute name="/bin/chmod" arguments="+x #aclScriptPath#" timeout="10" />
    <cfexecute name="#aclScriptPath#"
        variable="aclSyncResult"
        errorVariable="aclSyncError"
        timeout="30" />

    <cftry><cffile action="delete" file="#aclScriptPath#"><cfcatch type="any"></cfcatch></cftry>

<cfcatch type="any">
    <!--- Non-fatal: DB state remains correct. --->
</cfcatch>
</cftry>
</cfif>
