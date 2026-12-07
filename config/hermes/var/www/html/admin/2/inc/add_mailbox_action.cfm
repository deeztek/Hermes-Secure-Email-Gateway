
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
ADD MAILBOX ACTION HANDLER
Creates a new mailbox user across all required systems:
1. recipients table (SVF policy, encryption flags, auth_type)
2. mailboxes table (Dovecot userdb: username, quota, active)
3. user_settings table (quarantine notifications, bayes, download)
4. LDAP (user entry + cn=mailboxes group)
5. Ciphermail (CLITool registration + encryption properties)
6. cert_generation_queue (async S/MIME + PGP cert gen)

Requires form variables:
- username, domain_id, display_name, quota_gb
- policy, reports, train_bayes, download_msg
- auth_type, remoteauth_domain (if remote)
- pdf_enabled, smime_enabled, pgp_enabled, sign
- ca, validity, cert_encryption, cert_algorithm (if S/MIME)
- pgp_encryption (if PGP)
--->


<cfinclude template="generate_customtrans.cfm">

<!--- VALIDATE REQUIRED FIELDS --->
<cfif NOT StructKeyExists(form, "username") OR trim(form.username) EQ "">
    <cfset session.m = 10>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<cfif NOT StructKeyExists(form, "domain_id") OR NOT IsNumeric(form.domain_id)>
    <cfset session.m = 11>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- VALIDATE USERNAME FORMAT (alphanumeric + dots + hyphens + underscores) --->
<cfset cleanUsername = LCase(trim(form.username))>
<cfif NOT REFind("^[a-z0-9._-]+$", cleanUsername)>
    <cfset session.m = 12>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- LOOK UP THE DOMAIN --->
<cfquery name="getDomain" datasource="hermes">
    SELECT id, domain, default_quota_mb, type FROM domains
    WHERE id = <cfqueryparam value="#form.domain_id#" cfsqltype="cf_sql_integer">
    AND type IN ('mailbox', 'hybrid')
</cfquery>

<cfif getDomain.recordcount LT 1>
    <cfset session.m = 13>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- CONSTRUCT FULL EMAIL ADDRESS --->
<cfset recipientEmail = cleanUsername & "@" & getDomain.domain>

<!--- CHECK FOR DUPLICATE IN RECIPIENTS TABLE --->
<cfquery name="checkDuplicate" datasource="hermes">
    SELECT id FROM recipients WHERE recipient = <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif checkDuplicate.recordcount GTE 1>
    <cfset session.m = 14>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- CHECK FOR DUPLICATE IN MAILBOXES TABLE --->
<cfquery name="checkMailboxDuplicate" datasource="hermes">
    SELECT id FROM mailboxes WHERE username = <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif checkMailboxDuplicate.recordcount GTE 1>
    <cfset session.m = 14>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- CHECK FOR DUPLICATE IN MAILBOX ALIASES --->
<cfquery name="checkAliasDuplicate" datasource="hermes">
    SELECT id FROM mailbox_aliases WHERE alias_address = <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif checkAliasDuplicate.recordcount GTE 1>
    <cfset session.m = 14>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- CHECK FOR DUPLICATE IN VIRTUAL RECIPIENTS --->
<cfquery name="checkVirtualDuplicate" datasource="hermes">
    SELECT id FROM virtual_recipients WHERE virtual_address = <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">
</cfquery>

<cfif checkVirtualDuplicate.recordcount GTE 1>
    <cfset session.m = 14>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<cfif checkMailboxDuplicate.recordcount GTE 1>
    <cfset session.m = 14>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- VALIDATE QUOTA --->
<cfparam name="form.quota_gb" default="5">
<cfif NOT IsNumeric(form.quota_gb) OR form.quota_gb LTE 0>
    <cfset session.m = 15>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>
<cfset quotaBytes = Round(form.quota_gb * 1024 * 1024 * 1024)>

<!--- VALIDATE DISPLAY NAME --->
<cfparam name="form.display_name" default="#cleanUsername#">
<cfset displayName = trim(form.display_name)>
<cfif displayName EQ "">
    <cfset displayName = cleanUsername>
</cfif>
<!--- The name goes into Nextcloud and LDAP scripts, pages and e-mails.
     See unsafe_text_chars.cfm for the refused characters. --->
<cfinclude template="unsafe_text_chars.cfm">
<cfif REFind(unsafeTextRegex, displayName) GT 0>
    <cfset session.m = 19>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- VALIDATE TIMEZONE: one of Java's zone IDs, as the dropdown offers. --->
<cfif StructKeyExists(form, "timezone") AND trim(form.timezone) NEQ ""
      AND NOT CreateObject("java", "java.time.ZoneId").getAvailableZoneIds().contains(JavaCast("string", trim(form.timezone)))>
    <cfset session.m = 20>
    <cflocation url="add_mailbox.cfm" addtoken="no">
</cfif>

<!--- VALIDATE POLICY --->
<cfparam name="form.policy" default="">
<cfif form.policy NEQ "">
    <cfquery name="checkPolicy" datasource="hermes">
        SELECT policy_id FROM spam_policies WHERE policy_id = <cfqueryparam value="#form.policy#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfif checkPolicy.recordcount LT 1>
        <cfset m="Add Mailbox: invalid policy">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
</cfif>

<!--- VALIDATE REPORTS --->
<cfparam name="form.reports" default="YES">
<cfif NOT ListFindNoCase("YES,NO", form.reports)>
    <cfset m="Add Mailbox: invalid reports value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE TRAIN BAYES --->
<cfparam name="form.train_bayes" default="0">
<cfif form.train_bayes NEQ "0" AND form.train_bayes NEQ "1">
    <cfset m="Add Mailbox: invalid train_bayes value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE DOWNLOAD MSG --->
<cfparam name="form.download_msg" default="0">
<cfif form.download_msg NEQ "0" AND form.download_msg NEQ "1">
    <cfset m="Add Mailbox: invalid download_msg value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE PDF ENABLED --->
<cfparam name="form.pdf_enabled" default="2">
<cfif form.pdf_enabled NEQ "1" AND form.pdf_enabled NEQ "2">
    <cfset m="Add Mailbox: invalid pdf_enabled value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE SMIME ENABLED --->
<cfparam name="form.smime_enabled" default="2">
<cfif form.smime_enabled NEQ "1" AND form.smime_enabled NEQ "2">
    <cfset m="Add Mailbox: invalid smime_enabled value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE SIGN --->
<cfparam name="form.sign" default="2">
<cfif form.sign NEQ "1" AND form.sign NEQ "2">
    <cfset m="Add Mailbox: invalid sign value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE PGP ENABLED --->
<cfparam name="form.pgp_enabled" default="2">
<cfif form.pgp_enabled NEQ "1" AND form.pgp_enabled NEQ "2">
    <cfset m="Add Mailbox: invalid pgp_enabled value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- VALIDATE AUTH TYPE --->
<cfparam name="form.auth_type" default="local">
<cfif form.auth_type NEQ "local" AND form.auth_type NEQ "remote">
    <cfset m="Add Mailbox: invalid auth_type value">
    <cfinclude template="error.cfm">
    <cfabort>
</cfif>

<!--- PRO GATE: RemoteAuth is a Pro feature. Defense in depth against a
     direct POST bypassing the disabled UI on Community Edition. --->
<cfif form.auth_type EQ "remote">
    <cfset isPro = isDefined("session.edition") AND session.edition EQ "Pro">
    <cfif NOT isPro>
        <cfset m="Add Mailbox: Remote Authentication requires a Pro License.">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
</cfif>

<!--- VALIDATE REMOTEAUTH DOMAIN (required if auth_type is remote) --->
<cfparam name="form.remoteauth_domain" default="">
<cfparam name="form.remote_first_name" default="">
<cfparam name="form.remote_last_name" default="">
<cfset remoteFirstName = "">
<cfset remoteLastName = "">
<cfif form.auth_type EQ "remote">
    <cfif form.remoteauth_domain EQ "">
        <cfset m="Add Mailbox: RemoteAuth domain is required when auth type is Remote">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
    <cfquery name="checkRemoteauthDomain" datasource="hermes">
        SELECT id, remote_dn_pattern FROM remoteauth_mappings
        WHERE domain_name = <cfqueryparam value="#form.remoteauth_domain#" cfsqltype="cf_sql_varchar">
        AND enabled = 1
    </cfquery>
    <cfif checkRemoteauthDomain.recordcount LT 1>
        <cfset m="Add Mailbox: invalid RemoteAuth domain">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>

    <!--- When the DN pattern references {firstname}/{lastname}, the admin must
         supply the real AD values so the seeAlso DN resolves correctly. --->
    <cfif FindNoCase("{firstname}", checkRemoteauthDomain.remote_dn_pattern) GT 0>
        <cfif Trim(form.remote_first_name) EQ "">
            <cfset session.m = 17>
            <cflocation url="add_mailbox.cfm" addtoken="no">
        </cfif>
        <cfset remoteFirstName = Trim(form.remote_first_name)>
        <cfif REFind(unsafeTextRegex, remoteFirstName) GT 0>
            <cfset session.m = 19>
            <cflocation url="add_mailbox.cfm" addtoken="no">
        </cfif>
    </cfif>
    <cfif FindNoCase("{lastname}", checkRemoteauthDomain.remote_dn_pattern) GT 0>
        <cfif Trim(form.remote_last_name) EQ "">
            <cfset session.m = 18>
            <cflocation url="add_mailbox.cfm" addtoken="no">
        </cfif>
        <cfset remoteLastName = Trim(form.remote_last_name)>
        <cfif REFind(unsafeTextRegex, remoteLastName) GT 0>
            <cfset session.m = 19>
            <cflocation url="add_mailbox.cfm" addtoken="no">
        </cfif>
    </cfif>
</cfif>

<!--- VALIDATE PASSWORD (required for local auth) --->
<cfparam name="form.password" default="">
<cfif form.auth_type EQ "local">
    <cfif trim(form.password) EQ "">
        <cfset session.m = 16>
        <cflocation url="add_mailbox.cfm" addtoken="no">
    </cfif>
    <cfif Len(trim(form.password)) LT 12>
        <cfset session.m = 16>
        <cflocation url="add_mailbox.cfm" addtoken="no">
    </cfif>
    <!--- HIBP breach check.
         Gated on form.hibp, matching inc/system_user_actions.cfm. It used to
         be unconditional, and check_hibp.cfm fails CLOSED: a non-200 from
         api.pwnedpasswords.com sets session.m=100 and redirects, so on a
         gateway without outbound 443 no mailbox could be created at all. A
         system user could, because that form has always offered the choice.
         Default is YES, so checking stays on unless an administrator turns it
         off for this submission. --->
    <cfparam name="form.hibp" default="YES">
    <cfif form.hibp is "YES">
        <cfset nextstep = "hibp_done">
        <cfset hibpRedirectUrl = "add_mailbox.cfm">
        <cfinclude template="check_hibp.cfm">
    </cfif>
</cfif>

<!--- VALIDATE NEXTCLOUD TOGGLE --->
<cfparam name="form.nextcloud_enabled" default="0">
<cfif form.nextcloud_enabled NEQ "0" AND form.nextcloud_enabled NEQ "1">
    <cfset form.nextcloud_enabled = 0>
</cfif>

<!--- VALIDATE 2FA ENFORCEMENT FLAG (#225).
     Stored on recipients.enforce_mfa as the admin-policy bit. Does NOT
     touch LDAP at create time — new users always go into cn=one_factor.
     The bootstrap problem (Authelia's 2FA enrollment requires email
     verification, but a fresh mailbox has no working mail client yet)
     is solved by app-layer restriction instead: when enforce_mfa=1 and
     the user is not yet in cn=two_factor, the user portal limits them
     to the bootstrap surfaces (Account Settings, My App Passwords,
     Set Up Your Devices, Webmail) so they can mint an app password,
     read the welcome email in their mail client, then come back and
     click Enable 2FA themselves. See
     /users/2/inc/check_enforce_mfa_restriction.cfm. --->
<cfparam name="form.enforce_mfa" default="0">
<cfif form.enforce_mfa NEQ "0" AND form.enforce_mfa NEQ "1">
    <cfset form.enforce_mfa = 0>
</cfif>
<cfset ldapAccessControl = "one_factor">

<!--- VALIDATE S/MIME OPTIONS (if enabled) --->
<cfparam name="form.ca" default="">
<cfparam name="form.validity" default="1825">
<cfparam name="form.cert_encryption" default="2048">
<cfparam name="form.cert_algorithm" default="sha256">

<cfif form.smime_enabled EQ "1" AND form.ca NEQ "">
    <cfquery name="checkCA" datasource="hermes">
        SELECT id FROM ca_settings WHERE id = <cfqueryparam value="#form.ca#" cfsqltype="cf_sql_integer">
    </cfquery>
    <cfif checkCA.recordcount LT 1>
        <cfset m="Add Mailbox: invalid CA">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
    <cfif NOT ListFind("365,730,1095,1460,1825", form.validity)>
        <cfset m="Add Mailbox: invalid validity period">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
    <cfif form.cert_encryption NEQ "2048" AND form.cert_encryption NEQ "4096">
        <cfset m="Add Mailbox: invalid certificate key length">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
    <cfif NOT ListFind("sha256,sha512", form.cert_algorithm)>
        <cfset m="Add Mailbox: invalid certificate hash algorithm">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
</cfif>

<!--- VALIDATE PGP OPTIONS (if enabled) --->
<cfparam name="form.pgp_encryption" default="2048">
<cfif form.pgp_enabled EQ "1">
    <cfif form.pgp_encryption NEQ "2048" AND form.pgp_encryption NEQ "4096">
        <cfset m="Add Mailbox: invalid PGP key size">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
</cfif>

<!--- ====================================================================
     ALL VALIDATION PASSED - BEGIN CREATION

     The creation steps themselves live in mailbox_provision_core.cfm so
     that a flow which provisions a mailbox for an address that already
     exists runs exactly these steps rather than a second copy of them.
     ==================================================================== --->
<cfset provisionMode = "create">
<cfinclude template="mailbox_provision_core.cfm">

<!--- A hybrid domain's mail goes to its default (the provider) unless a
     recipient has its own route, so a mailbox added here received nothing.
     Converting a relay recipient sets the route; this does the same, the way
     edit_internal_recipient_backend.cfm does: lmtp to the built-in server,
     and, if a domain catch-all would rewrite the address before Postfix picks
     a route, an entry pointing the address at itself (system = '3', as a
     conversion writes it). An address with its own entry is left alone. --->
<cfif getDomain.type EQ "hybrid">
    <cfquery datasource="hermes">
        UPDATE recipients
           SET backend_transport = 'lmtp',
               backend_server    = 'hermes_dovecot',
               backend_port      = 24,
               backend_tls       = NULL
         WHERE recipient = <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <cfquery name="hybOwnEntry" datasource="hermes">
        SELECT (SELECT COUNT(*) FROM virtual_recipients WHERE LOWER(virtual_address) = <cfqueryparam value="#LCase(recipientEmail)#" cfsqltype="cf_sql_varchar">)
             + (SELECT COUNT(*) FROM mailbox_aliases WHERE LOWER(alias_address) = <cfqueryparam value="#LCase(recipientEmail)#" cfsqltype="cf_sql_varchar">) AS n
    </cfquery>
    <cfif Val(hybOwnEntry.n) EQ 0>
        <cfquery name="hybCatchAll" datasource="hermes">
            SELECT 'virtual' AS src FROM virtual_recipients
             WHERE LOWER(virtual_address) = <cfqueryparam value="@#LCase(getDomain.domain)#" cfsqltype="cf_sql_varchar">
            UNION ALL
            SELECT 'alias' AS src FROM mailbox_aliases
             WHERE LOWER(alias_address) = <cfqueryparam value="@#LCase(getDomain.domain)#" cfsqltype="cf_sql_varchar">
               AND delivers_to <> 'discard:silently'
        </cfquery>
        <cfif hybCatchAll.recordcount GTE 1>
            <cfif hybCatchAll.src EQ "virtual">
                <cfquery datasource="hermes">
                    INSERT INTO virtual_recipients (virtual_address, maps, system)
                    VALUES (<cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">,
                            <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">, '3')
                </cfquery>
            <cfelse>
                <cfquery datasource="hermes">
                    INSERT INTO mailbox_aliases (alias_address, delivers_to, domain_id)
                    VALUES (<cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">,
                            <cfqueryparam value="#recipientEmail#" cfsqltype="cf_sql_varchar">,
                            <cfqueryparam value="#getDomain.id#" cfsqltype="cf_sql_integer">)
                </cfquery>
            </cfif>
        </cfif>
    </cfif>
</cfif>

<!--- HANDOVER NOTE. The welcome email lands in the new mailbox, which the
     user can only read in webmail, so anyone who goes straight to Outlook or
     a phone never sees its app password warning. The success message shows a
     note for the admin to send along with the password instead. No password
     goes in it; only what view_mailboxes.cfm needs to word it. --->
<cfquery name="getHandoverHost" datasource="hermes">
    SELECT value2 FROM parameters2 WHERE module = 'console' AND parameter = 'console.host'
</cfquery>
<cfset session.newMailboxNote = {
    "email": recipientEmail,
    "remote": (form.auth_type EQ "remote"),
    "webmail": (form.nextcloud_enabled EQ "1"),
    "host": getHandoverHost.value2
}>

<!--- SUCCESS --->
<cfset session.m = 1>
<cflocation url="view_mailboxes.cfm" addtoken="no">
