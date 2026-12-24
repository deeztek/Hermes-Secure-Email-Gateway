<!DOCTYPE html>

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

<html lang="en">

<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes SEG | Email Server - Mailboxes</title>
  <cfinclude template="./inc/html_head.cfm" />
</head>

<body class="layout-fixed sidebar-expand-lg bg-body-tertiary">
<div class="app-wrapper">

  <cfinclude template="./inc/top_navbar.cfm" />
  <cfinclude template="./inc/main_sidebar.cfm" />

  <main class="app-main">
    <div class="content-header">
      <div class="container-fluid">
        <div class="row mb-2">
          <div class="col-sm-6">
            <h1 class="m-0">Email Server - Mailboxes</h1>
          </div>
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="index.cfm">Home</a></li>
              <li class="breadcrumb-item">Email Server</li>
              <li class="breadcrumb-item active">Mailboxes</li>
            </ol>
          </div>
        </div>
      </div>
    </div>

    <div class="app-content">
      <div class="container-fluid">

<cfparam name="m" default="0">
<cfparam name="action" default="">

<cfif StructKeyExists(session, "m") AND session.m is not "">
  <cfset m = session.m>
  <cfset session.m = "">
</cfif>
<cfif StructKeyExists(form, "action") AND form.action is not "">
  <cfset action = form.action>
</cfif>

<!--- RETRY / DISMISS FAILED CERT QUEUE JOBS (#364) --->
<cfinclude template="./inc/cert_queue_failures_action.cfm">

<!--- ACTION HANDLERS --->
<cfif action is "edit_mailbox">
  <cfinclude template="./inc/edit_mailbox_action.cfm">
<cfelseif action is "edit_mailbox_encryption">
  <cfinclude template="./inc/edit_mailbox_encryption_action.cfm">
<cfelseif action is "edit_mailbox_access_control">
  <cfinclude template="./inc/edit_mailbox_access_control_action.cfm">
<cfelseif action is "edit_mailbox_send_as">
  <cfinclude template="./inc/edit_mailbox_send_as_action.cfm">
<cfelseif action is "save_mailbox_delegates" OR action is "rebuild_mailbox_delegates">
  <cfinclude template="./inc/mailbox_delegate_actions.cfm">
<cfelseif action is "delete_mailbox">
  <cfinclude template="./inc/delete_mailbox_action.cfm">
<cfelseif action is "rotate_nc_password">
  <cfinclude template="./inc/rotate_nc_password_action.cfm">
<cfelseif action is "sync_nextcloud_mail">
  <cfinclude template="./inc/sync_nextcloud_mail_action.cfm">
<cfelseif action is "resend_mobile_setup">
  <cfinclude template="./inc/admin_resend_mobile_setup_action.cfm">
</cfif>

<!--- Edition check --->
<cfset isPro = isDefined("session.edition") AND session.edition EQ "Pro">

<!--- SUCCESS / ERROR MESSAGES --->
<cfif m EQ 1>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    Mailbox created successfully.
    <cfif StructKeyExists(session, "smimeQueued") AND session.smimeQueued GT 0>
      <br><cfoutput>#session.smimeQueued#</cfoutput> S/MIME certificate(s) queued for background generation.
      <cfset session.smimeQueued = "">
    </cfif>
    <cfif StructKeyExists(session, "pgpQueued") AND session.pgpQueued GT 0>
      <br><cfoutput>#session.pgpQueued#</cfoutput> PGP keyring(s) queued for background generation.
      <cfset session.pgpQueued = "">
    </cfif>
  </div>
  <!--- Note for the admin to send with the password. The welcome email goes
       to the new mailbox, so a user who sets up Outlook or a phone first
       never reads it; this note reaches them where the password does. --->
  <cfif StructKeyExists(session, "newMailboxNote") AND IsStruct(session.newMailboxNote)>
    <cfset hn = session.newMailboxNote>
    <cfset session.newMailboxNote = "">
    <cfset hnNl = Chr(10)>
    <cfset hnPortal = "https://" & hn.host & "/users">
    <cfset hnText = "Your new email address is " & hn.email & "." & hnNl & hnNl
        & (hn.remote ? "Sign in with your email address and your usual organization password." : "Sign in with your email address and the password I am sending you separately.") & hnNl
        & "That password works only in a web browser:" & hnNl
        & "- User portal: " & hnPortal & hnNl
        & (hn.webmail ? "- Webmail: https://" & hn.host & "/nc" & hnNl : "")
        & hnNl
        & "IMPORTANT: Your password will NOT work in Outlook, Apple Mail, the mail app on your phone or any other email app. "
        & "Before you set up any of them, sign in to the user portal at " & hnPortal
        & " and click Set Up Your Devices. It creates an app password for each device and walks you through the setup. "
        & "Use that app password in the email app, not your sign-in password.">
    <div class="card card-outline card-warning mb-3">
      <div class="card-header">
        <h3 class="card-title"><i class="fas fa-paper-plane me-1"></i> Send this to the user with their password</h3>
      </div>
      <div class="card-body">
        <p class="mb-2">The welcome email goes to the new mailbox, which the user can only read in webmail. Most users set up Outlook or their phone first, where their password does not work. Please send them this note along with the password (or before, for an organization password).</p>
        <textarea class="form-control mb-2" id="handoverNote" rows="10" readonly><cfoutput>#EncodeForHTML(hnText)#</cfoutput></textarea>
        <button type="button" class="btn btn-sm btn-primary" id="copyHandoverNote"><i class="fas fa-copy me-1"></i> Copy</button>
        <span class="text-success small ms-2 d-none" id="copyHandoverDone">Copied.</span>
      </div>
    </div>
    <script>
      document.getElementById('copyHandoverNote').addEventListener('click', function() {
        var note = document.getElementById('handoverNote');
        var done = function() { document.getElementById('copyHandoverDone').classList.remove('d-none'); };
        if (navigator.clipboard && window.isSecureContext) {
          navigator.clipboard.writeText(note.value).then(done);
        } else {
          note.select();
          document.execCommand('copy');
          done();
        }
      });
    </script>
  </cfif>
<cfelseif m EQ 2>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    Mailbox updated successfully.
    <cfif StructKeyExists(session, "passwordChanged") AND session.passwordChanged>
      Password has been changed.
      <cfset session.passwordChanged = "">
    </cfif>
  </div>
<cfelseif m EQ 3>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    Mailbox deleted successfully.
  </div>
<cfelseif m EQ 4>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    Encryption settings updated successfully.
    <cfif StructKeyExists(session, "smimeQueued") AND session.smimeQueued GT 0>
      <br><cfoutput>#session.smimeQueued#</cfoutput> S/MIME certificate(s) queued for background generation.
      <cfset session.smimeQueued = "">
    </cfif>
    <cfif StructKeyExists(session, "pgpQueued") AND session.pgpQueued GT 0>
      <br><cfoutput>#session.pgpQueued#</cfoutput> PGP keyring(s) queued for background generation.
      <cfset session.pgpQueued = "">
    </cfif>
  </div>
<cfelseif m EQ 5>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    2FA devices reset. The user will be prompted to re-register on their next sign-in.
  </div>
<cfelseif m EQ 15>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Quota must be a positive number.
  </div>
<cfelseif m EQ 20>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Missing required form fields.
  </div>
<cfelseif m EQ 21>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Mailbox not found.
  </div>
<cfelseif m EQ 22>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Password must be at least 12 characters.
  </div>
<cfelseif m EQ 55>
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-exclamation-triangle"></i> Mailbox Saved, Webmail Not Provisioned</h4>
    The mailbox was saved, but the Nextcloud Mail account could not be set up, so webmail will show no mail account for this user. Everything else about the mailbox is working: IMAP, SMTP and the user portal are unaffected. Save the mailbox again to retry.
    <cfif StructKeyExists(session, "cmdOutput") AND Len(Trim(session.cmdOutput))>
      <br><br><code><cfoutput>#HTMLEditFormat(session.cmdOutput)#</cfoutput></code>
    </cfif>
  </div>
<cfelseif m EQ 84>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Display Name and the Personal Information fields cannot contain these characters: <code>&lt; &gt; &quot; ` $ \</code> or line breaks. Apostrophes, ampersands and accented letters are fine.
  </div>
<cfelseif m EQ 85>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    The Timezone is not valid. Choose one from the list.
  </div>
<cfelseif m EQ 99>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Compromised Password</h4>
    This password has been found in a data breach and cannot be used. Please choose a different password.
  </div>
<cfelseif m EQ 50>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Invalid mailbox id for NC password rotation.
  </div>
<cfelseif m EQ 51>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Error</h4>
    Mailbox not found for NC password rotation.
  </div>
<cfelseif m EQ 52>
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-exclamation-triangle"></i> Not Applicable</h4>
    This mailbox does not have Nextcloud enabled, so there is no NC internal password to rotate.
  </div>
<cfelseif m EQ 53>
  <cfset rotatedNcUser = StructKeyExists(session, "rotateNcUser") ? session.rotateNcUser : "">
  <cfset session.rotateNcUser = "">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> NC Internal Password Rotated</h4>
    <p class="mb-0">NC internal password rotated for <strong><cfoutput>#HTMLEditFormat(rotatedNcUser)#</cfoutput></strong>. The new value is random, never displayed, and never used by anything user-facing &mdash; this is purely defense-in-depth.</p>
  </div>
<cfelseif m EQ 54>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Rotation Failed</h4>
    <p class="mb-0">Could not rotate the NC internal password. <cfif StructKeyExists(session, "rotateNcError")><cfoutput>Details: #HTMLEditFormat(session.rotateNcError)#</cfoutput><cfset session.rotateNcError = ""></cfif></p>
  </div>
<cfelseif m EQ 56>
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-exclamation-triangle"></i> Not Applicable</h4>
    This mailbox does not have Nextcloud enabled, so there is no Nextcloud Mail account to sync.
  </div>
<cfelseif m EQ 57>
  <cfset syncedNcUser = StructKeyExists(session, "syncNcUser") ? session.syncNcUser : "">
  <cfset session.syncNcUser = "">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Nextcloud Mail Sync Started</h4>
    <p class="mb-0">Sync started for <strong><cfoutput>#HTMLEditFormat(syncedNcUser)#</cfoutput></strong>. It runs in the background and can take a while on a large mailbox. Reload Nextcloud Mail to see new folders.</p>
  </div>
<cfelseif m EQ 58>
  <cfset syncedNcUser = StructKeyExists(session, "syncNcUser") ? session.syncNcUser : "">
  <cfset session.syncNcUser = "">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Sync Failed</h4>
    <p class="mb-0">No Nextcloud Mail account was found for <strong><cfoutput>#HTMLEditFormat(syncedNcUser)#</cfoutput></strong>, or Nextcloud could not be reached.</p>
  </div>
<cfelseif m EQ 60>
  <cfset sendAsTarget = StructKeyExists(session, "sendAsTarget") ? session.sendAsTarget : "">
  <cfset sendAsCount  = StructKeyExists(session, "sendAsCount") ? session.sendAsCount : 0>
  <cfset session.sendAsTarget = "">
  <cfset session.sendAsCount = "">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Send As Updated</h4>
    <p class="mb-0"><cfoutput><strong>#HTMLEditFormat(sendAsTarget)#</strong> may now send as <strong>#HTMLEditFormat(sendAsCount)#</strong> address<cfif sendAsCount NEQ 1>es</cfif>.</cfoutput> Any alias not selected has had its permission revoked. Send As from Shared Mailboxes and Delegates is managed on those screens.</p>
  </div>
<cfelseif m EQ 61>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Send As Not Updated</h4>
    <p class="mb-0">The Send As permissions could not be saved and nothing was changed. Reload the page and try again.</p>
  </div>
<cfelseif m EQ 63>
  <cfset dlgTarget = StructKeyExists(session, "delegatesTarget") ? session.delegatesTarget : "">
  <cfset dlgCount  = StructKeyExists(session, "delegatesCount") ? Val(session.delegatesCount) : 0>
  <cfset session.delegatesTarget = "">
  <cfset session.delegatesCount = "">
  <cfquery name="getDlgMsgSharing" datasource="hermes">
    SELECT value2 FROM parameters2 WHERE module = 'dovecot' AND parameter = 'sharing.enabled'
  </cfquery>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Delegates Updated</h4>
    <p class="mb-0"><cfoutput><strong>#HTMLEditFormat(dlgTarget)#</strong> now has <strong>#dlgCount#</strong> delegate<cfif dlgCount NEQ 1>s</cfif>.</cfoutput>
    <cfif getDlgMsgSharing.recordcount GTE 1 AND getDlgMsgSharing.value2 EQ "yes">
      A delegate with Full Access sees this mailbox under <strong>Shared/</strong> in their mail client after it refreshes its folder list.
    <cfelse>
      Mailbox Sharing is off, so Full Access takes effect when it is turned back on under Email Server, Settings. Send As works now.
    </cfif></p>
  </div>
<cfelseif m EQ 64>
  <cfset session.delegatesTarget = "">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Delegates Not Updated</h4>
    <p class="mb-0">Full Access needs Mailbox Sharing, which is turned off. Turn it on under <a href="view_email_server_settings.cfm">Email Server &gt; Settings</a>, or grant Send As only. Nothing was changed.</p>
  </div>
<cfelseif m EQ 65>
  <cfset session.delegatesTarget = "">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Delegates Not Updated</h4>
    <p class="mb-0">The delegates could not be saved. Reload the page and try again.</p>
  </div>
<cfelseif m EQ 67>
  <cfset dlgTarget = StructKeyExists(session, "delegatesTarget") ? session.delegatesTarget : "">
  <cfset session.delegatesTarget = "">
  <cfset session.delegatesCount = "">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Folder Permissions Not Written</h4>
    <p class="mb-0">The delegates of <cfoutput><strong>#HTMLEditFormat(dlgTarget)#</strong></cfoutput> were saved, but their folder permissions could not be written to the mailbox. Until they are, a delegate you removed may still have access. Check that the <strong>hermes_dovecot</strong> container is running, then click <strong>Actions &gt; Delegates</strong> on the mailbox and <strong>Rebuild Access</strong>.</p>
  </div>
<cfelseif m EQ 66>
  <cfset dlgTarget = StructKeyExists(session, "delegatesTarget") ? session.delegatesTarget : "">
  <cfset session.delegatesTarget = "">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Delegate Access Rebuilt</h4>
    <p class="mb-0">Folder permissions and subscriptions for <cfoutput><strong>#HTMLEditFormat(dlgTarget)#</strong></cfoutput> were rewritten, including folders created since the delegates were added.</p>
  </div>
<cfelseif m EQ 62>
  <cfset sharedAddr = StructKeyExists(session, "sharedConvertedAddr") ? session.sharedConvertedAddr : "">
  <cfset session.sharedConvertedAddr = "">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Converted to a shared mailbox</h4>
    <p class="mb-1"><cfoutput><strong>#HTMLEditFormat(sharedAddr)#</strong></cfoutput> is now a shared mailbox.
    Every message is still there and it carries on receiving mail at the same address. The user's login
    has been removed.</p>
    <cfset convertedMembers = StructKeyExists(session, "sharedConvertedMembers") ? Val(session.sharedConvertedMembers) : 0>
    <cfset session.sharedConvertedMembers = 0>
    <cfif convertedMembers GT 0>
    <p class="mb-0"><small>Its <cfoutput><strong>#convertedMembers#</strong></cfoutput> delegate<cfif convertedMembers NEQ 1>s are<cfelse> is</cfif> now
    a member with the same access. Review members under
    <a href="view_shared_mailboxes.cfm">Email Server &gt; Shared Mailboxes</a>.</small></p>
    <cfelse>
    <p class="mb-0"><small><strong>Nobody can open it yet.</strong> Assign members under
    <a href="view_shared_mailboxes.cfm">Email Server &gt; Shared Mailboxes</a>.</small></p>
    </cfif>
  </div>
<cfelseif m EQ 100>
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fas fa-exclamation-triangle"></i> Password Check Unavailable</h4>
    Could not reach api.pwnedpasswords.com to check this password. Either give the gateway outbound HTTPS access to it, or set <strong>Check Password Against haveibeenpwned.com</strong> to NO.
  </div>
<cfelseif m EQ 80>
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-check"></i> Setup profile sent</h4>
    <p class="mb-0">A mobile setup profile email was sent to <strong><cfoutput>#HTMLEditFormat(StructKeyExists(session, "adminResendTarget") ? session.adminResendTarget : "")#</cfoutput></strong>. The link expires in 30 minutes and works only once.</p>
    <cfset session.adminResendTarget = "">
  </div>
<cfelseif m EQ 81>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Mailbox not found</h4>
    Could not send mobile setup profile &mdash; the selected mailbox could not be found or is not an active user mailbox.
  </div>
<cfelseif m EQ 82>
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fa fa-ban"></i> Setup profile generation failed</h4>
    <p class="mb-0"><cfif StructKeyExists(session, "adminResendError")><cfoutput>#HTMLEditFormat(session.adminResendError)#</cfoutput><cfset session.adminResendError = ""><cfelse>An unknown error occurred while generating the setup profile.</cfif></p>
  </div>
<cfelseif m EQ 83>
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
    <h4><i class="icon fas fa-exclamation-triangle"></i> Setup profile staged but email failed</h4>
    <p class="mb-0">The setup profile was generated successfully but the notification email could not be sent. <cfif StructKeyExists(session, "adminResendError")><cfoutput>Details: #HTMLEditFormat(session.adminResendError)#</cfoutput><cfset session.adminResendError = ""></cfif></p>
  </div>
</cfif>

<!--- BACKEND SERVER UPDATE MESSAGES
      edit_internal_recipient_backend.cfm sets session.backendMessage and
      redirects to whichever list it was opened from. Only the Relay
      Recipients list read it, so saving from here showed no confirmation at
      all and left the key set in the session, where it then surfaced as a
      stale success banner the next time Relay Recipients was opened.
      Same block as view_internal_recipients.cfm, worded for mailboxes. --->
<cfif StructKeyExists(session, "backendMessage")>
  <cfif session.backendMessage EQ "success_default">
    <div class="alert alert-success alert-dismissible">
      <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
      <h4><i class="icon fa fa-check"></i> Success!</h4>
      Mail delivery override cleared. Mail for the selected mailboxes is delivered locally again.
    </div>
  <cfelseif session.backendMessage EQ "success_revert">
      <cfset revertN = StructKeyExists(session, "revertCount") ? Val(session.revertCount) : 0>
      <div class="alert alert-success alert-dismissible">
          <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
          <h4><i class="icon fa fa-check"></i> Success!</h4>
          <p class="mb-1"><cfoutput><strong>#revertN#</strong> mailbox<cfif revertN NEQ 1>es</cfif></cfoutput>
          reverted to relay <cfoutput><cfif revertN NEQ 1>recipients<cfelse>recipient</cfif></cfoutput>.
          Mail goes to the domain's backend again.</p>
          <p class="mb-0"><small>The <cfoutput><cfif revertN NEQ 1>mailboxes and their contents were<cfelse>mailbox and its contents were</cfif></cfoutput>
          deleted. The <cfoutput><cfif revertN NEQ 1>recipients themselves are<cfelse>recipient itself is</cfif></cfoutput>
          untouched and still <cfoutput><cfif revertN NEQ 1>receive<cfelse>receives</cfif></cfoutput> mail at the domain's backend.</small></p>
      </div>
      <cfset StructDelete(session, "revertCount")>
  <cfelseif session.backendMessage EQ "success_builtin">
      <cfset builtinN = StructKeyExists(session, "builtinCount") ? Val(session.builtinCount) : 0>
      <cfset builtinS = StructKeyExists(session, "builtinSkipped") ? session.builtinSkipped : "">
  <cfset builtinE = StructKeyExists(session, "builtinExempted") ? Val(session.builtinExempted) : 0>
      <div class="alert alert-success alert-dismissible">
          <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
          <h4><i class="icon fa fa-check"></i> Success!</h4>
          <p class="mb-1"><cfoutput><strong>#builtinN#</strong> recipient<cfif builtinN NEQ 1>s</cfif></cfoutput>
          now <cfoutput><cfif builtinN NEQ 1>have mailboxes<cfelse>has a mailbox</cfif></cfoutput> on this server, and mail is
          no longer sent on to the previous backend. Existing logins are unchanged.</p>
          <p class="mb-0"><small>Their domain is now a hybrid domain, so these appear under
          <strong>Email Server &gt; Mailboxes</strong>. Recipients you did not convert carry on
          going to the provider as before.</small></p>
          <cfoutput><cfif builtinE GT 0>
          <p class="mb-0 mt-2"><small><strong>#builtinE#</strong> catch-all
          <cfif builtinE NEQ 1>exemptions were<cfelse>exemption was</cfif> created so their mail
          reaches the new <cfif builtinE NEQ 1>mailboxes<cfelse>mailbox</cfif>. The rest of the
          domain is redirected exactly as before.</small></p>
          </cfif></cfoutput>
<cfif Len(Trim(builtinS))>
          <p class="mb-0 mt-2"><small><strong>Skipped, no matching domain record:</strong>
          <cfoutput>#HTMLEditFormat(builtinS)#</cfoutput></small></p>
          </cfif>
      </div>
      <cfset StructDelete(session, "builtinCount")>
      <cfset StructDelete(session, "builtinSkipped")>
  <cfset StructDelete(session, "builtinExempted")>
  <cfelseif session.backendMessage EQ "success_custom">
    <div class="alert alert-success alert-dismissible">
      <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
      <h4><i class="icon fa fa-check"></i> Success!</h4>
      Mail delivery updated. Mail for the selected mailboxes now goes to the backend you specified; the mailboxes themselves are kept.
    </div>
  </cfif>
  <cfset StructDelete(session, "backendMessage")>
</cfif>

<!--- QUERY ALL MAILBOXES --->
<!--- #226 Phase 2B: per-domain dept name list, used by the Edit
     Mailbox modal's department datalist (typeahead). Sets
     variables.deptOptionsByDomain + deptOptionsByDomainJson. --->
<cfinclude template="./inc/get_dept_options.cfm" />

<cfquery name="getMailboxes" datasource="hermes">
    SELECT m.id, m.username, m.name, m.quota, m.active, m.created, m.modified, m.domain_id,
           m.nextcloud_enabled AS mb_nextcloud,
           COALESCE(q.bytes, 0) AS used_bytes,
           d.domain, d.default_quota_mb, d.type AS domain_type,
           COALESCE(dt.transport, '') AS domain_transport,
           /* Where this mailbox's mail actually goes, decided once here so the
              cell below and the filter above cannot disagree, and so the
              filter can offer only the states that occur. */
           CASE
             WHEN r.backend_server IS NOT NULL AND r.backend_server <> ''
                  AND r.backend_server LIKE '%hermes_dovecot%'      THEN 'local_override'
             WHEN r.backend_server IS NOT NULL AND r.backend_server <> '' THEN 'routed'
             WHEN r.id IS NULL                                      THEN 'unknown'
             WHEN COALESCE(dt.transport, '') LIKE '%hermes_dovecot%' THEN 'local_domain'
             ELSE 'not_delivered'
           END AS delivery_state,
           r.id AS recipient_id, r.id AS theID, r.id AS theOtherID,
           r.policy_id, r.auth_type, r.remoteauth_domain, r.enforce_mfa,
           r.backend_server, r.backend_port, r.backend_tls, r.backend_transport,
           IF(r.pdf_enabled = 1, 'YES', 'NO') AS pdf_enabled,
           IF(r.smime_enabled = '1', 'YES', 'NO') AS smime_enabled,
           IF(r.pgp_enabled = 1, 'YES', 'NO') AS pgp_enabled,
           IF(r.digital_sign = '1', 'YES', 'NO') AS digital_sign,
           sp.policy_name,
           IF(us.report_enabled = 'NO', 'NO', 'YES') AS report_enabled,
           IF(us.train_bayes = 1, 'YES', 'NO') AS train_bayes,
           IF(us.download_msg = 1, 'YES', 'NO') AS download_msg,
           COALESCE(us.ldap_username, '') AS ldap_username,
           IF(rc.user_id IS NULL, 'NO', 'YES') AS cert,
           IF(rk.user_id IS NULL, 'NO', 'YES') AS keystore,
           <!--- Every alias this mailbox may send as, comma joined.
                A correlated subquery rather than another LEFT JOIN: joining
                sender_login_maps would multiply this row once per grant, and
                the GROUP BY would hide the fan-out rather than prevent it. --->
           (SELECT GROUP_CONCAT(slm.sender ORDER BY slm.sender ASC SEPARATOR ',')
              FROM sender_login_maps slm
             WHERE slm.login_user = m.username
               AND slm.sender    <> m.username) AS send_as_list,
           <!--- Who may work in this mailbox (#427), as
                delegate|full_access|send_as, comma joined. Subquery for the
                same reason as send_as_list. --->
           (SELECT GROUP_CONCAT(CONCAT(md.delegate_username, '|', md.full_access, '|', md.send_as)
                                ORDER BY md.delegate_username ASC SEPARATOR ',')
              FROM mailbox_delegates md
             WHERE md.owner_username = LOWER(m.username)) AS delegate_list
    FROM mailboxes m
    INNER JOIN domains d ON m.domain_id = d.id AND d.type IN ('mailbox', 'hybrid')
    LEFT JOIN transport dt ON dt.id = d.transport_id
    LEFT JOIN quota2 q ON q.username = m.username
    LEFT JOIN recipients r ON r.recipient = m.username
    LEFT JOIN spam_policies sp ON sp.policy_id = r.policy_id
    LEFT JOIN user_settings us ON us.email = m.username
    LEFT JOIN recipient_certificates rc ON r.id = rc.user_id
    LEFT JOIN recipient_keystores rk ON r.id = rk.user_id
    WHERE m.mailbox_type = 'user'
    GROUP BY m.id
    ORDER BY m.username ASC
</cfquery>

<!--- QUERY LDAP FOR TWO_FACTOR GROUP MEMBERS (single query for all users) --->
<cfset twoFactorMembers = "">
<cftry>
    <cfexecute name="/usr/local/bin/docker"
        arguments="exec hermes_ldap ldapsearch -Y EXTERNAL -H ldapi://%2Fvar%2Frun%2Fslapd%2Fldapi -b 'cn=two_factor,ou=groups,dc=hermes,dc=local' -LLL member"
        variable="twoFactorMembers"
        errorVariable="ldapError"
        timeout="30">
    </cfexecute>
<cfcatch type="any">
    <cfset twoFactorMembers = "">
</cfcatch>
</cftry>

<!--- GET ALL POLICIES FOR EDIT MODAL --->
<cfquery name="getAllPolicies" datasource="hermes">
    SELECT policy_id, policy_name, default_policy FROM spam_policies
    WHERE custom = '1' OR default_policy = '1'
    ORDER BY default_policy DESC, policy_name ASC
</cfquery>

<!--- CHECK FOR PENDING CERT JOBS --->
<cfquery name="getPendingJobs" datasource="hermes">
    SELECT recipient_email, job_type, status FROM cert_generation_queue
    WHERE status IN ('pending', 'processing')
</cfquery>
<cfset pendingJobMap = {}>
<cfloop query="getPendingJobs">
    <cfif NOT StructKeyExists(pendingJobMap, getPendingJobs.recipient_email)>
        <cfset pendingJobMap[getPendingJobs.recipient_email] = []>
    </cfif>
    <cfset ArrayAppend(pendingJobMap[getPendingJobs.recipient_email], getPendingJobs.job_type & ":" & getPendingJobs.status)>
</cfloop>

<!--- CHECK 2FA GROUP MEMBERSHIP VIA LDAP QUERY ON USER_SETTINGS --->
<!--- We check if the user's ldap_username is in the two_factor group by querying
     the LDAP group membership. For performance, we batch this in a single query
     against the user_settings table and check LDAP group membership. --->

<!--- GET MAILBOX DOMAINS FOR FILTER --->
<cfquery name="getFilterDomains" datasource="hermes">
    SELECT DISTINCT d.domain FROM domains d
    INNER JOIN mailboxes m ON m.domain_id = d.id
    WHERE d.type IN ('mailbox', 'hybrid')
    ORDER BY d.domain ASC
</cfquery>

<!--- Failed jobs: banner naming each mailbox, and failedJobMap for the rows (#364) --->
<cfinclude template="./inc/cert_queue_failures.cfm">

<!--- ADD MAILBOX BUTTON --->
<div class="d-flex justify-content-between align-items-center mb-3">
  <a href="add_mailbox.cfm" class="btn btn-primary"><i class="fa fa-plus fa-lg"></i>&nbsp;&nbsp;Add Mailbox</a>
</div>

<!--- Only the states that actually occur. Offering "Unknown (no recipient
     record)" on an installation that has none is a filter that can only
     ever return nothing, and two of these five are states you would hope
     never to see. Tallied from the same delivery_state the rows use, so
     the list cannot drift from the table. --->
<cfset deliveryStatesPresent = {}>
<cfloop query="getMailboxes">
    <cfset deliveryStatesPresent[getMailboxes.delivery_state] = true>
</cfloop>
<!--- One option per state, no collapsing. An earlier version folded
     "delivered here because the domain does" and "kept here by its own
     override" into a single Local option, which is precisely the
     distinction worth filtering on: the second is a converted recipient on
     a hybrid domain, sitting among ordinary mailboxes. Folding them also
     meant a host with only those two states offered one option, so the
     filter hid itself.

     A filter offering one option filters nothing, so it still hides when
     every mailbox is in the same state, which on a plain mailbox domain
     they all are. --->
<cfset showKept     = StructKeyExists(deliveryStatesPresent, "local_override")>
<cfset showLocal    = StructKeyExists(deliveryStatesPresent, "local_domain")>
<cfset showRouted   = StructKeyExists(deliveryStatesPresent, "routed")>
<cfset showStranded = StructKeyExists(deliveryStatesPresent, "not_delivered")>
<cfset showUnknown  = StructKeyExists(deliveryStatesPresent, "unknown")>

<!--- MAILBOXES DATATABLE --->
<div class="card">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-envelope me-2"></i>Mailboxes (<cfoutput>#getMailboxes.recordcount#</cfoutput>)</h3>
  </div>
  <div class="card-body">
    <!--- COLUMN FILTERS (#359). One row, laid out like Relay Recipients.
         Domain and Delivery match exact values (their handlers are with the
         DataTable init); the rest are regexes against what each cell
         displays. --->
    <div class="row g-2 align-items-end mb-3" id="mailboxFilters">
      <cfif getFilterDomains.recordcount GTE 1>
      <div class="col-auto">
        <label class="form-label small mb-0" for="domainFilter">Domain</label>
        <select class="form-select form-select-sm" id="domainFilter">
          <option value="">All Domains</option>
          <cfoutput query="getFilterDomains">
            <option value="#HTMLEditFormat(domain)#">#HTMLEditFormat(domain)#</option>
          </cfoutput>
        </select>
      </div>
      </cfif>
      <cfif StructCount(deliveryStatesPresent) GT 1>
      <div class="col-auto">
        <label class="form-label small mb-0" for="deliveryFilter">Delivery</label>
        <select class="form-select form-select-sm" id="deliveryFilter">
          <option value="">All</option>
          <cfif showLocal><option value="Local">Local</option></cfif>
          <cfif showKept><option value="Kept">Kept here (converted)</option></cfif>
          <cfif showRouted><option value="Routed">Routed elsewhere</option></cfif>
          <cfif showStranded><option value="Elsewhere">Not delivered here (needs attention)</option></cfif>
          <cfif showUnknown><option value="Unknown">Unknown (no recipient record)</option></cfif>
        </select>
      </div>
      </cfif>
      <div class="col-auto">
        <label class="form-label small mb-0" for="fltAuth">Auth</label>
        <select class="form-select form-select-sm mb-filter" id="fltAuth" data-col="10">
          <option value="">All</option><option value="^\s*LOCAL">Local</option><option value="^\s*REMOTE">Remote</option>
        </select>
      </div>
      <div class="col-auto">
        <label class="form-label small mb-0" for="flt2fa">2FA</label>
        <select class="form-select form-select-sm mb-filter" id="flt2fa" data-col="11">
          <option value="">All</option><option value="Enrolled">Enrolled</option><option value="Required">Required</option><option value="^\s*None\s*$">None</option>
        </select>
      </div>
      <div class="col-auto">
        <label class="form-label small mb-0" for="fltPolicy">Policy</label>
        <select class="form-select form-select-sm mb-filter" id="fltPolicy" data-col="12">
          <option value="">All</option>
        </select>
      </div>
      <div class="col-auto">
        <label class="form-label small mb-0" for="fltNotify">Notifications</label>
        <select class="form-select form-select-sm mb-filter" id="fltNotify" data-col="13">
          <option value="">All</option><option value="^\s*YES\s*$">Yes</option><option value="^\s*NO\s*$">No</option>
        </select>
      </div>
      <div class="col-auto">
        <label class="form-label small mb-0" for="fltNextcloud">Nextcloud</label>
        <select class="form-select form-select-sm mb-filter" id="fltNextcloud" data-col="22">
          <option value="">All</option><option value="^\s*YES\s*$">Yes</option><option value="^\s*NO\s*$">No</option>
        </select>
      </div>
      <div class="col-auto">
        <label class="form-label small mb-0" for="fltStatus">Status</label>
        <select class="form-select form-select-sm mb-filter" id="fltStatus" data-col="23">
          <option value="">All</option><option value="^\s*Active\s*$">Active</option><option value="^\s*Inactive\s*$">Inactive</option>
        </select>
      </div>
      <div class="col-auto">
        <button type="button" class="btn btn-sm btn-outline-secondary" id="fltReset">Reset filters</button>
      </div>
    </div>
    <div class="table-responsive">
    <table id="mailboxesTable" class="table table-bordered table-striped" style="width:100%">
      <thead>
        <tr>
          <th>Actions</th>
          <th>S/MIME</th>
          <th>PGP</th>
          <th>Email</th>
          <th>Send As</th>
          <th>Delegates</th>
          <th>Display Name</th>
          <th>Domain</th>
          <th>Mail Delivery</th>
          <th>Quota</th>
          <th>Auth</th>
          <th>2FA</th>
          <th>Policy</th>
          <th>Notifications</th>
          <th>Train Bayes</th>
          <th>Download Msgs</th>
          <th>PDF Encrypt</th>
          <th>S/MIME Encrypt</th>
          <th>PGP Encrypt</th>
          <th>Sign All</th>
          <th>S/MIME Cert</th>
          <th>PGP Keyring</th>
          <th>Nextcloud</th>
          <th>Status</th>
        </tr>
      </thead>
      <tbody>
        <cfoutput query="getMailboxes">
        <cfset quotaGb = quota / 1024 / 1024 / 1024>
        <cfset usedGb = Val(used_bytes) / 1024 / 1024 / 1024>
        <cfset quotaPct = quota GT 0 ? Round(Val(used_bytes) / quota * 100) : 0>
        <cfset hasPendingJobs = StructKeyExists(pendingJobMap, username)>
        <cfset recipientLdapUser = ldap_username NEQ "" ? LCase(ldap_username) : LCase(username)>
        <cfset isTwoFactor = twoFactorMembers CONTAINS "cn=#recipientLdapUser#,ou=users,dc=hermes,dc=local">
        <tr>
          <td>
            <div class="d-flex gap-1 align-items-start">
            <button type="button" class="btn btn-sm btn-outline-secondary mb-toggle-details" title="Show details"><i class="fas fa-chevron-down"></i></button>
            <div class="dropdown">
              <button class="btn btn-sm btn-secondary dropdown-toggle" type="button" data-bs-toggle="dropdown">
                Actions
              </button>
              <ul class="dropdown-menu">
                <li><a class="dropdown-item" href="##" onclick="loadEditModal(#id#); return false;"><i class="fas fa-edit me-2"></i>Edit Options</a></li>
                <li><a class="dropdown-item" href="##" onclick="loadEncryptionModal(#id#, '#JSStringFormat(username)#'); return false;"><i class="fas fa-lock me-2"></i>Edit Encryption</a></li>
                <li><a class="dropdown-item" href="##" onclick="loadAccessControlModal(#id#, '#JSStringFormat(username)#', '#JSStringFormat(ldap_username)#'); return false;"><i class="fas fa-mobile-alt me-2"></i>Reset 2FA Devices</a></li>
                <li><a class="dropdown-item" href="##" onclick="loadSendAsModal(#id#, '#JSStringFormat(username)#'); return false;"><i class="fas fa-paper-plane me-2"></i>Send As</a></li>
                <li><a class="dropdown-item" href="##" onclick="loadDelegatesModal(#id#); return false;"><i class="fas fa-user-friends me-2"></i>Delegates</a></li>
                <cfif Val(recipient_id) GT 0>
                  <li><a class="dropdown-item" href="edit_internal_recipient_backend.cfm?ids=#recipient_id#&returnTo=mailboxes"><i class="fas fa-route me-2"></i>Edit Mail Delivery</a></li>
                </cfif>
                <li><a class="dropdown-item" href="view_mailbox_app_passwords.cfm?mailbox_id=#id#"><i class="fas fa-key me-2"></i>Manage App Passwords</a></li>
                <li><a class="dropdown-item" href="##" onclick="confirmResendMobileSetup(#id#, '#JSStringFormat(username)#'); return false;"><i class="fas fa-mobile-alt me-2"></i>Send Mobile Setup Profile</a></li>
                <cfif Val(mb_nextcloud) EQ 1>
                  <li><a class="dropdown-item" href="##" onclick="syncNextcloudMail(#id#); return false;"><i class="fas fa-rotate me-2"></i>Sync Nextcloud Mail</a></li>
                  <li><a class="dropdown-item" href="##" onclick="confirmRotateNcPassword(#id#, '#JSStringFormat(username)#'); return false;"><i class="fas fa-sync-alt me-2"></i>Rotate NC Internal Password</a></li>
                </cfif>
                <li><hr class="dropdown-divider"></li>
                <li><a class="dropdown-item text-danger" href="##" onclick="confirmDelete(#id#, '#JSStringFormat(username)#'); return false;"><i class="fas fa-trash me-2"></i>Delete</a></li>
              </ul>
            </div>
            </div>
          </td>
          <td><a href="view_recipient_certificates.cfm?type=1&id=#theID#" class="btn btn-secondary btn-sm" role="button" title="Manage S/MIME Certificates"><i class="fas fa-user-shield"></i></a></td>
          <td><a href="view_recipient_keyrings.cfm?type=1&id=#theOtherID#" class="btn btn-secondary btn-sm" role="button" title="Manage PGP Keyrings"><i class="fas fa-user-lock"></i></a></td>
          <td>#HTMLEditFormat(username)#</td>
          <!--- Send As grants as chips. Read-only here; the grant is made in
               Actions > Send As. Capped width with wrapping so a mailbox with
               many grants grows the row downwards rather than pushing every
               later column further right on a table that is already wide.

               The query excludes the self-row. Every mailbox has one, so
               including it would put a chip for the mailbox's own address on
               every single row, which says nothing: this column is for
               ALTERNATE identities. --->
          <td>
            <cfif Trim(send_as_list) is "">
              <span class="text-muted">None</span>
            <cfelse>
              <div class="d-flex flex-wrap gap-1" style="max-width: 22rem;">
                <cfloop from="1" to="#ListLen(send_as_list)#" index="saIdx">
                  <span class="badge bg-light text-dark border">#HTMLEditFormat(Trim(ListGetAt(send_as_list, saIdx)))#</span>
                </cfloop>
              </div>
            </cfif>
          </td>
          <!--- Delegates of this mailbox as chips, each tagged FA (Full
               Access) and/or SA (Send As). Read-only; managed in
               Actions > Delegates. --->
          <td>
            <cfif Trim(delegate_list) is "">
              <span class="text-muted">None</span>
            <cfelse>
              <div class="d-flex flex-wrap gap-1" style="max-width: 22rem;">
                <cfloop list="#delegate_list#" index="dlgItem">
                  <cfset dlgParts = ListToArray(dlgItem, "|", true)>
                  <span class="badge bg-light text-dark border">#HTMLEditFormat(dlgParts[1])#<cfif ArrayLen(dlgParts) GTE 2 AND Val(dlgParts[2]) EQ 1> <span class="badge bg-primary" title="Full Access">FA</span></cfif><cfif ArrayLen(dlgParts) GTE 3 AND Val(dlgParts[3]) EQ 1> <span class="badge bg-secondary" title="Send As">SA</span></cfif></span>
                </cfloop>
              </div>
            </cfif>
          </td>
          <td>#HTMLEditFormat(name)#</td>
          <!--- Same badge the Domains list uses. Hybrid is a property of the
                domain, not of any one mailbox, and naming it here is what
                makes the Mail Delivery column next to it readable: on a hybrid
                domain, Local means this mailbox is one of the ones kept here
                while the rest of the domain relays. --->
          <!--- data-search is the domain alone. The Domain filter below matches
                this column exactly, anchored at both ends, and without this the
                badge would put "domain.tld Hybrid" in the cell's search text
                and the filter would match nothing. Same trap the Delivery
                filter hit. --->
          <td data-search="#HTMLEditFormat(domain)#">
            #HTMLEditFormat(domain)#
            <cfif domain_type EQ "hybrid">
              <br><span class="badge bg-info text-dark" title="Some recipients on this domain have mailboxes here; the rest are relayed to the domain's backend.">Hybrid</span>
            </cfif>
          </td>
          <!--- Mail Delivery. A mailbox whose mail is routed away looks
                entirely normal everywhere else in this table, so without this
                an administrator has no way to tell it receives nothing.

                data-search carries what the Delivery filter below matches,
                rather than the filter reading the cell itself. DataTables
                takes a DOM-sourced cell's search text from its innerHTML with
                tags stripped, which leaves the markup's own leading newline
                and indentation in front of the badge word, so a start-anchored
                filter on that word matched nothing and every Delivery option
                emptied the whole table. The token comes first so the anchor
                works, and the backend detail follows it so the global search
                box still finds a mailbox by the host its mail goes to. --->
          <!--- This column used to read "no override" as "delivered locally",
               which is only true on a mailbox domain. On a hybrid domain no
               override means the domain default applies, and the domain
               default there is the provider, so the mailbox receives nothing.
               It showed a green Local badge for a mailbox that was dead.

               So the answer now comes from where mail actually goes: an
               explicit override to the built-in server, an override to
               somewhere else, or the domain's own transport. --->
          <cfset deliveryPort  = Val(backend_port) GT 0 ? Val(backend_port) : 25>
          <cfset deliveryState = delivery_state>
          <cfswitch expression="#deliveryState#">
            <cfcase value="local_override"><cfset deliverySearch = "Kept here converted override local"></cfcase>
            <cfcase value="routed"><cfset deliverySearch = "Routed #Trim(backend_server)#:#deliveryPort#"></cfcase>
            <cfcase value="unknown"><cfset deliverySearch = "Unknown no recipient record"></cfcase>
            <cfcase value="local_domain"><cfset deliverySearch = "Local domain delivers here"></cfcase>
            <cfdefaultcase><cfset deliverySearch = "Elsewhere not delivered here #Trim(domain_transport)#"></cfdefaultcase>
          </cfswitch>
          <td data-search="#EncodeForHTMLAttribute(deliverySearch)#">
            <cfif deliveryState EQ "local_override">
              <span class="badge bg-success">Local</span>

            <cfelseif deliveryState EQ "routed">
              <span class="badge bg-warning text-dark">Routed</span>
              <div class="small text-muted">
                to #HTMLEditFormat(backend_server)#:#deliveryPort#
                <cfif Len(Trim(backend_tls))><br>TLS: #HTMLEditFormat(backend_tls)#</cfif>
              </div>
              <div class="small text-muted"><em>mailbox kept, not delivered to</em></div>
            <cfelseif deliveryState EQ "unknown">
              <!--- The recipients join is a LEFT JOIN. No row means no routing
                   record exists at all, which is not the same as "delivers
                   locally" and should not be shown as if it were. --->
              <span class="badge bg-secondary">Unknown</span>
              <div class="small text-muted">no recipient record</div>
            <cfelseif deliveryState EQ "local_domain">
              <span class="badge bg-success">Local</span>
            <cfelse>
              <!--- A mailbox on a hybrid domain with no override. The domain
                   default sends its mail to the provider, so this mailbox
                   exists and receives nothing. Red, because it is broken
                   rather than merely configured oddly. --->
              <span class="badge bg-danger">Not delivered here</span>
              <div class="small text-muted">
                domain default sends to
                <cfif Len(Trim(domain_transport))>#HTMLEditFormat(domain_transport)#<cfelse>the domain backend</cfif>
              </div>
              <div class="small text-muted"><em>this mailbox receives nothing</em></div>
            </cfif>
          </td>
          <td data-order="#quotaPct#" class="#quotaPct GTE 90 ? 'text-danger' : ''#">
            <!--- Under 1 GB in MB, so a small mailbox does not read as 0.00 GB --->
            <cfif usedGb GTE 1>#NumberFormat(usedGb, "0.0")# GB<cfelse>#NumberFormat(usedGb * 1024, "0.0")# MB</cfif> of
            <cfif quotaGb GTE 1>
              <cfif quotaGb EQ Int(quotaGb)>#Int(quotaGb)#<cfelse>#NumberFormat(quotaGb, "0.0")#</cfif> GB
            <cfelse>
              #NumberFormat(quotaGb, "0.00")# GB
            </cfif>
            (#quotaPct#%)
          </td>
          <!--- The RemoteAuth connection was only in a title attribute, so
                which directory a mailbox authenticates against was invisible
                unless you hovered. Mappings can differ in transport now, so
                it is worth reading at a glance. Matches view_internal_recipients. --->
          <td>
            <cfif auth_type EQ "remote">
              <span class="badge bg-primary"><i class="fas fa-cloud me-1"></i>REMOTE</span>
              <cfif Len(Trim(remoteauth_domain))>
                <small class="text-muted ms-1">#EncodeForHTML(Trim(remoteauth_domain))#</small>
              <cfelse>
                <small class="text-danger ms-1" title="auth_type is remote but no RemoteAuth mapping is recorded, so this mailbox cannot sign in">no mapping</small>
              </cfif>
            <cfelse>
              <span class="badge bg-secondary">LOCAL</span>
              <small class="text-muted ms-1">N/A</small>
            </cfif>
          </td>
          <td><!--- 2FA column: two orthogonal states, two independent pills.
                "Enrolled" reads cn=two_factor LDAP membership (user has
                registered a 2FA device — Authelia challenges them at
                sign-in). "Required" reads recipients.enforce_mfa (admin
                policy — set via Edit Options). A user can be enrolled
                voluntarily without admin enforcement, and admin can
                enforce without the user yet being enrolled, so the two
                must be displayed independently. (#225 Phase 1.5 + Phase 2)
            --->
            <cfif isTwoFactor>
              <span class="badge bg-success me-1" title="User has registered a 2FA device (TOTP, security key, or Duo Push). Authelia challenges them at sign-in."><i class="fas fa-shield-alt me-1"></i>Enrolled</span>
            </cfif>
            <cfif Val(enforce_mfa) EQ 1>
              <span class="badge bg-warning text-dark" title="Admin requires 2FA &mdash; set via Edit Options. Independent of enrollment state."><i class="fas fa-exclamation-triangle me-1"></i>Required</span>
            </cfif>
            <cfif NOT isTwoFactor AND Val(enforce_mfa) NEQ 1>
              <!--- Was an em dash, which at this size reads as an underscore
                    and looks like a fault rather than a state. --->
              <span class="text-muted">None</span>
            </cfif>
          </td>
          <td>#HTMLEditFormat(policy_name)#</td>
          <td><cfif report_enabled NEQ "NO"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif train_bayes EQ "YES"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif download_msg EQ "YES"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif pdf_enabled EQ "YES"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif smime_enabled EQ "YES"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif pgp_enabled EQ "YES"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif digital_sign EQ "YES"><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif cert EQ "YES"><span class="badge bg-success"><i class="fas fa-certificate me-1"></i>YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif><cfif hasPendingJobs AND smime_enabled EQ "YES"><br><span class="badge bg-warning text-dark"><i class="fas fa-spinner fa-spin"></i></span></cfif><cfif StructKeyExists(failedJobMap, LCase(username)) AND StructKeyExists(failedJobMap[LCase(username)], "smime")><br><span class="badge bg-danger" title="#EncodeForHTMLAttribute(failedJobMap[LCase(username)].smime)#">Failed</span></cfif></td>
          <td><cfif keystore EQ "YES"><span class="badge bg-success"><i class="fas fa-key me-1"></i>YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif><cfif hasPendingJobs AND pgp_enabled EQ "YES"><br><span class="badge bg-warning text-dark"><i class="fas fa-spinner fa-spin"></i></span></cfif><cfif StructKeyExists(failedJobMap, LCase(username)) AND StructKeyExists(failedJobMap[LCase(username)], "pgp")><br><span class="badge bg-danger" title="#EncodeForHTMLAttribute(failedJobMap[LCase(username)].pgp)#">Failed</span></cfif></td>
          <td><cfif mb_nextcloud EQ 1><span class="badge bg-success">YES</span><cfelse><span class="badge bg-secondary">NO</span></cfif></td>
          <td><cfif active EQ 1><span class="badge bg-success">Active</span><cfelse><span class="badge bg-danger">Inactive</span></cfif></td>
        </tr>
        </cfoutput>
      </tbody>
      <tfoot>
        <tr>
          <th>Actions</th>
          <th>S/MIME</th>
          <th>PGP</th>
          <th>Email</th>
          <th>Send As</th>
          <th>Delegates</th>
          <th>Display Name</th>
          <th>Domain</th>
          <th>Mail Delivery</th>
          <th>Quota</th>
          <th>Auth</th>
          <th>2FA</th>
          <th>Policy</th>
          <th>Notifications</th>
          <th>Train Bayes</th>
          <th>Download Msgs</th>
          <th>PDF Encrypt</th>
          <th>S/MIME Encrypt</th>
          <th>PGP Encrypt</th>
          <th>Sign All</th>
          <th>S/MIME Cert</th>
          <th>PGP Keyring</th>
          <th>Nextcloud</th>
          <th>Status</th>
        </tr>
      </tfoot>
    </table>
    </div><!--- /.table-responsive --->
  </div>
</div>

<!--- ================================================================
     EDIT OPTIONS MODAL
     ================================================================ --->
<div class="modal fade" id="editMailboxModal" tabindex="-1">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="edit_mailbox">
        <input type="hidden" name="mailbox_id" id="editMailboxId">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-edit me-2"></i>Edit Mailbox Options</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">

          <!--- Email (read-only) --->
          <div class="form-group mb-3">
            <label><strong>Email Address</strong></label>
            <input type="text" class="form-control" id="editEmail" readonly disabled>
          </div>

          <!--- Display Name --->
          <div class="form-group mb-3">
            <label><strong>Display Name</strong></label>
            <input type="text" class="form-control" name="edit_display_name" id="editDisplayName">
          </div>

          <!---
            Personal Information (#226). Pro-only fields used by signature
            placeholder substitution ({{user.first_name}}, {{user.title}},
            {{user.phone}}, etc.) and by department signature resolution.
            Visible but disabled in Community with an upsell badge; same
            pattern as the domain Organization Information card. Action
            handler skips the UPDATE on Community so existing values
            survive a Pro->Community downgrade.
          --->
          <div class="form-group mb-3">
            <a class="d-block text-decoration-none collapsed" data-bs-toggle="collapse"
               href="#editPersonalInfo" role="button" aria-expanded="false">
              <i class="fas fa-chevron-right me-1"></i>
              <strong>Personal Information</strong>
              <span class="text-muted small ms-1">(used in organizational signatures)</span>
              <cfif isPro>
                <span class="badge bg-success ms-2">PRO</span>
              <cfelse>
                <span class="badge bg-warning text-dark ms-2"><i class="fas fa-lock"></i> PRO</span>
              </cfif>
            </a>
            <div class="collapse mt-2 ps-3 border-start" id="editPersonalInfo">
              <cfif NOT isPro>
                <div class="alert alert-warning py-2 mb-3 small">
                  <i class="fas fa-star text-warning me-1"></i>
                  <strong>Available in Pro Edition.</strong>
                  Personal information is used for signature placeholder substitution
                  (<code>{{user.first_name}}</code>, <code>{{user.title}}</code>, etc.)
                  and department-based signature templates.
                  <a href="https://www.hermesseg.io" target="_blank">Learn More &rarr;</a>
                </div>
              </cfif>
              <div class="row">
                <div class="col-md-6 mb-2">
                  <label class="form-label small mb-1">First Name</label>
                  <input type="text" class="form-control" name="edit_first_name" id="editFirstName" maxlength="64" <cfif NOT isPro>disabled</cfif>>
                </div>
                <div class="col-md-6 mb-2">
                  <label class="form-label small mb-1">Last Name</label>
                  <input type="text" class="form-control" name="edit_last_name" id="editLastName" maxlength="64" <cfif NOT isPro>disabled</cfif>>
                </div>
              </div>
              <div class="mb-2">
                <label class="form-label small mb-1">Title</label>
                <input type="text" class="form-control" name="edit_title" id="editTitle" maxlength="128" placeholder="e.g. Senior Engineer" <cfif NOT isPro>disabled</cfif>>
              </div>
              <div class="row">
                <div class="col-md-6 mb-2">
                  <label class="form-label small mb-1">Phone</label>
                  <input type="text" class="form-control" name="edit_phone" id="editPhone" maxlength="64" placeholder="e.g. +1 555 555 0100" <cfif NOT isPro>disabled</cfif>>
                </div>
                <div class="col-md-6 mb-2">
                  <label class="form-label small mb-1">Mobile</label>
                  <input type="text" class="form-control" name="edit_mobile" id="editMobile" maxlength="64" <cfif NOT isPro>disabled</cfif>>
                </div>
              </div>
              <div class="mb-2">
                <label class="form-label small mb-1">Department</label>
                <input type="text" class="form-control" name="edit_department" id="editDepartment" maxlength="64" placeholder="e.g. Sales, Engineering" list="editDeptDataList" autocomplete="off" <cfif NOT isPro>disabled</cfif>>
                <datalist id="editDeptDataList"></datalist>
                <small class="form-text text-muted">Type a new department or pick an existing one for this domain.</small>
                <small class="text-muted">Determines which signature template applies. Leave blank to use the domain default.</small>
              </div>
            </div>
          </div>

          <!--- Quota --->
          <div class="form-group mb-3">
            <label><strong>Mailbox Quota (GB)</strong></label>
            <input type="number" class="form-control" name="edit_quota_gb" id="editQuotaGb" step="0.01" min="0.01" required>
          </div>

          <!--- Active --->
          <div class="form-group mb-3">
            <label><strong>Status</strong></label>
            <select class="form-control" name="edit_active" id="editActive">
              <option value="1">Active</option>
              <option value="0">Inactive</option>
            </select>
          </div>

          <!--- SVF Policy --->
          <div class="form-group mb-3">
            <label><strong>SVF Policy to Assign</strong></label>
            <select class="form-control" name="edit_policy" id="editPolicy">
              <cfoutput query="getAllPolicies">
                <option value="#policy_id#">#policy_name#<cfif default_policy EQ '1'> (Default)</cfif></option>
              </cfoutput>
            </select>
          </div>

          <!--- Quarantine Notifications --->
          <div class="form-group mb-3">
            <label><strong>Quarantine Notifications</strong></label>
            <p class="help-block">When enabled, users receive an email notification each time a message is quarantined, with a one-click release button.</p>
            <select class="form-control" name="edit_reports" id="editReports">
              <option value="YES">Enabled</option>
              <option value="NO">Disabled</option>
            </select>
          </div>

          <!--- Train Bayes --->
          <div class="form-group mb-3">
            <label><strong>Train Bayes Filter from User Portal</strong></label>
            <div class="alert alert-danger">
              <h5><i class="icon fas fa-exclamation-triangle"></i> Warning!</h5>
              <p>Ensure you do <strong>NOT</strong> enable for inexperienced recipients. Improperly training Bayes Filter will affect ALL recipients</p>
            </div>
            <select class="form-control" name="edit_train_bayes" id="editTrainBayes">
              <option value="0">Disable</option>
              <option value="1">Enable</option>
            </select>
          </div>

          <!--- Download Messages --->
          <div class="form-group mb-3">
            <label><strong>Download Messages from User Portal</strong></label>
            <div class="alert alert-danger">
              <h5><i class="icon fas fa-exclamation-triangle"></i> Warning!</h5>
              <p>Enabling can expose recipients to malware</p>
            </div>
            <select class="form-control" name="edit_download_msg" id="editDownloadMsg">
              <option value="0">Disable</option>
              <option value="1">Enable</option>
            </select>
          </div>

          <!--- Nextcloud --->
          <div class="form-group mb-3">
            <label><strong>Nextcloud Webmail</strong></label>
            <select class="form-control" name="edit_nextcloud_enabled" id="editNextcloud">
              <option value="0">Disable</option>
              <option value="1">Enable</option>
            </select>
            <small class="form-text text-warning" id="editNextcloudHint" style="display:none;"><i class="fas fa-exclamation-triangle me-1"></i>A new password is required when enabling Nextcloud for an existing user. Set the password below to create their email profile in the Mail app.</small>
            <div id="editNextcloudDeleteGroup" style="display:none;" class="mt-2">
              <div class="form-check">
                <input class="form-check-input" type="checkbox" name="nc_keep_account" id="ncKeepAccount" value="1" checked>
                <label class="form-check-label" for="ncKeepAccount">
                  Keep Nextcloud account data (calendar, contacts, files)
                </label>
              </div>
              <small class="form-text text-danger"><i class="fas fa-exclamation-triangle me-1"></i>When unchecked, the user's Nextcloud account and all associated data will be permanently deleted.</small>
            </div>
          </div>

          <!--- 2FA enforcement (#225) --->
          <div class="form-group mb-3">
            <label><strong>Two-Factor Authentication</strong></label>
            <select class="form-control" name="edit_enforce_mfa" id="editEnforceMfa">
              <option value="0">Disable</option>
              <option value="1">Enable</option>
            </select>
            <small class="form-text text-muted"><i class="fas fa-info-circle me-1"></i>When enabled, the user's web portal access becomes limited to <strong>Account Settings</strong>, <strong>My App Passwords</strong>, <strong>Set Up Your Devices</strong>, and <strong>Webmail &amp; Apps</strong> until they enable 2FA themselves. A banner directs them to Account Settings. After they click <em>Enable 2FA</em>, Authelia walks them through device registration (TOTP, security key, or Duo Push) on their next sign-in. Email, calendar, and contacts apps continue to work normally throughout &mdash; only the web portal is gated.</small>
          </div>

          <!--- Timezone --->
          <div class="form-group mb-3">
            <label><strong>Timezone</strong></label>
            <p class="help-block">Used for the user's vacation auto-reply schedule and dashboard timestamps. Defaults to system timezone; the user can change it in their Account Settings.</p>
            <select class="form-control" name="edit_timezone" id="editTimezone" style="width:100%;">
              <cfset zoneIdClass = createObject("java", "java.time.ZoneId")>
              <cfset availableZones = zoneIdClass.getAvailableZoneIds().toArray()>
              <cfset tzList = []>
              <cfloop array="#availableZones#" index="z">
                  <cfset ArrayAppend(tzList, z)>
              </cfloop>
              <cfset ArraySort(tzList, "textnocase")>
              <cfoutput>
              <cfloop array="#tzList#" index="z">
                <option value="#z#">#z#</option>
              </cfloop>
              </cfoutput>
            </select>
          </div>

          <!--- Auth Type (read-only) --->
          <div class="form-group mb-3">
            <label><strong>Authentication Type</strong></label>
            <input type="text" class="form-control" id="editAuthType" readonly disabled>
          </div>

          <!--- Change Password (local auth only) --->
          <div class="form-group mb-3" id="editPasswordGroup" style="display:none;">
            <label><strong>Change Password</strong></label>
            <div class="input-group">
              <input type="password" class="form-control" name="edit_password" id="editPasswordInput" minlength="12"
                     placeholder="Leave blank to keep current password">
              <button class="btn btn-outline-secondary" type="button" onclick="toggleEditPassword()" title="Show/Hide Password">
                <i class="fas fa-eye" id="editTogglePasswordIcon"></i>
              </button>
              <button class="btn btn-outline-primary" type="button" onclick="generateEditPassword()" title="Generate Password">
                <i class="fas fa-random"></i> Generate
              </button>
            </div>
            <small class="text-muted">Minimum 12 characters. No special characters. Leave blank to keep current password.</small>

            <!--- HIBP CHECK TOGGLE. Inside the password group, so it only
                 appears when a password is actually being set. Same control
                 System Users has always had; without it the breach check was
                 unconditional and fails closed, so a gateway with no outbound
                 443 could not change a mailbox password at all. --->
            <div class="mt-3">
              <label><strong>Check Password Against haveibeenpwned.com</strong></label>
              <select class="form-select" name="hibp">
                <option value="YES" selected>YES</option>
                <option value="NO">NO</option>
              </select>
              <small class="text-muted">
                Needs outbound HTTPS to api.pwnedpasswords.com. Set to NO on a
                gateway without outbound Internet access, or the password
                cannot be verified and will be refused.
              </small>
            </div>
          </div>

        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary">Save Changes</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- ================================================================
     EDIT ENCRYPTION MODAL
     ================================================================ --->
<div class="modal fade" id="editEncryptionModal" tabindex="-1">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="edit_mailbox_encryption">
        <input type="hidden" name="mailbox_id" id="encMailboxId">
        <input type="hidden" name="recipient_email" id="encRecipientEmail">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-lock me-2"></i>Edit Encryption</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>Editing encryption for: <strong id="encEmailDisplay"></strong></p>
          <cfinclude template="./inc/edit_encryption_form_fields.cfm">
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary">Save Encryption</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- ================================================================
     SEND AS MODAL

     Owns sender_login_maps for this mailbox: which addresses it may put
     in the From header. Lives here rather than on the alias page because
     an alias can have many destinations, and a single Send-As toggle on
     the alias would grant the permission to every member of a
     distribution list at once.

     Scoped to aliases on the mailbox's OWN domain. The action handler
     re-derives that set server-side, so a crafted POST cannot grant an
     address belonging to another domain.
     ================================================================ --->
<div class="modal fade" id="sendAsModal" tabindex="-1">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="edit_mailbox_send_as">
        <input type="hidden" name="mailbox_id" id="saMailboxId">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-paper-plane me-2"></i>Send As</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>Addresses <strong id="saMailboxLabel"></strong> is allowed to send from.</p>

          <div class="form-group mb-3">
            <label><strong>Allowed Addresses</strong></label>
            <select class="form-control" name="send_as_addresses" id="saAddresses" multiple placeholder="Type to search aliases..."></select>
            <small class="text-muted">
              Only aliases on this mailbox's own domain can be granted. This is
              independent of the alias's destinations: a mailbox does not need to
              receive an alias in order to send from it, and receiving one does not
              grant permission to send from it.
            </small>
          </div>

          <div class="alert alert-warning py-2 px-3 mb-0" id="saEmptyNotice" style="display:none;">
            No aliases exist on this mailbox's domain yet, so there is nothing to grant.
            Create one under <strong>Email Server &rarr; Aliases</strong> first.
          </div>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary">Save Send As</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- ================================================================
     DELEGATES MODAL (#427)

     Lets other mailboxes, on any mailbox domain (#436), open the whole
     mailbox (Full Access) and/or send as its address (Send As). Rows are
     built by loadDelegatesModal() from get_mailbox_delegates_json.cfm;
     unticking both boxes on a row removes that delegate on save. The
     handler re-derives who may be a delegate (active user mailboxes), so a
     crafted POST cannot add anything else.
     ================================================================ --->
<div class="modal fade" id="delegatesModal" tabindex="-1">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm" id="dlgForm">
        <input type="hidden" name="action" id="dlgAction" value="save_mailbox_delegates">
        <input type="hidden" name="owner_mailbox_id" id="dlgOwnerId">
        <input type="hidden" name="row_count" id="dlgRowCount" value="0">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-user-friends me-2"></i>Delegates</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>Mailboxes that may work in <strong id="dlgOwnerLabel"></strong>.</p>
          <ul class="small text-muted">
            <li><strong>Full Access</strong>: read, flag, move and delete messages in every folder. The mailbox appears under <strong>Shared/</strong> in the delegate's mail client. Needs Mailbox Sharing.</li>
            <li><strong>Send As</strong>: send with this mailbox's address in From.</li>
          </ul>

          <div class="alert alert-warning py-2 px-3" id="dlgSharingOff" style="display:none;">
            Mailbox Sharing is turned off under <strong>Email Server &rarr; Settings</strong>, so Full Access cannot be granted. Send As still works.
          </div>

          <table class="table table-sm align-middle">
            <thead>
              <tr><th>Delegate</th><th class="text-center">Full Access</th><th class="text-center">Send As</th><th></th></tr>
            </thead>
            <tbody id="dlgRows"></tbody>
          </table>
          <p class="text-muted small" id="dlgNone">No delegates yet.</p>

          <div class="input-group">
            <select class="form-select" id="dlgAddSelect"></select>
            <button type="button" class="btn btn-outline-primary" onclick="addDelegateRow(); return false;"><i class="fas fa-plus me-1"></i>Add</button>
          </div>
          <small class="text-muted">Any active mailbox can be a delegate, on this domain or another one. Mailboxes on other domains are listed under their own domain; check you have the right person before granting access.</small>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-outline-secondary me-auto" id="dlgRebuildBtn" onclick="rebuildDelegates(); return false;" title="Rewrite folder permissions and subscriptions, e.g. after the owner created new folders"><i class="fas fa-sync-alt me-1"></i>Rebuild Access</button>
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary">Save Delegates</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- ================================================================
     ACCESS CONTROL MODAL
     ================================================================ --->
<!--- RESET 2FA DEVICES MODAL (#225 Phase 1.5).
     Was previously the "Recipient Access Control" modal with a radio
     for one_factor vs two_factor. That radio is now redundant — Edit
     Options' enforce_mfa checkbox is the canonical admin policy, and
     LDAP group membership is driven by the user's own toggle in
     user_settings.cfm.

     Two modes:
     - DEFAULT: clear TOTP + WebAuthn devices so the user re-registers
       on next sign-in. "User lost their phone" recovery path.
     - NUCLEAR (opt-in checkbox): also remove from cn=two_factor LDAP
       group. Forces the user back into the bootstrap flow regardless
       of whether they self-enrolled before — useful for "admin
       overrides the user's voluntary 2FA" cases or full account
       reset where re-enrollment must be re-consented to. --->
<div class="modal fade" id="accessControlModal" tabindex="-1">
  <div class="modal-dialog">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="edit_mailbox_access_control">
        <input type="hidden" name="mailbox_id" id="acMailboxId">
        <input type="hidden" name="recipient_email" id="acRecipientEmail">
        <input type="hidden" name="ldap_username" id="acLdapUsername">
        <input type="hidden" name="delete_2fa_devices" value="1">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-mobile-alt me-2"></i>Reset 2FA Devices</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">

          <p>Reset Two-Factor Authentication devices for <strong id="acRecipientLabel"></strong>?</p>

          <div class="alert alert-warning mb-3">
            <p class="mb-2"><i class="fas fa-exclamation-triangle me-1"></i> This deletes all <strong>TOTP and WebAuthn</strong> devices registered to this user in Authelia. They will be guided through device re-registration on their next sign-in.</p>
            <p class="mb-0"><i class="fas fa-info-circle me-1"></i> <strong>Does not affect Duo Push.</strong> Duo enrollments are managed through the <a href="https://admin.duosecurity.com" target="_blank" rel="noopener">Duo Admin Console</a>.</p>
          </div>

          <div class="border rounded p-3 bg-light">
            <div class="form-check mb-0">
              <input class="form-check-input" type="checkbox" name="also_remove_from_two_factor" id="acAlsoRemove2faGroup" value="1">
              <label class="form-check-label" for="acAlsoRemove2faGroup">
                <strong>Also remove user from the 2FA group <span class="badge bg-danger ms-1">Nuclear</span></strong>
              </label>
            </div>
            <p class="mb-0 mt-2 small text-muted">By default this modal only deletes registered devices &mdash; the user stays under 2FA enforcement and re-registers on next login. Check this option to <strong>also move the user out of <code>cn=two_factor</code> back to <code>cn=one_factor</code></strong>. Use this when the user must restart 2FA from scratch (e.g., admin override of a voluntary enrollment, or a full account reset). If the per-mailbox <em>Two-Factor Authentication</em> policy in Edit Options is still <em>Enable</em>, the user will be sent through the bootstrap flow on their next portal visit.</p>
          </div>

        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-warning"><i class="fas fa-redo me-1"></i> Reset Devices</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- ================================================================
     DELETE CONFIRMATION MODAL
     ================================================================ --->
<div class="modal fade" id="deleteMailboxModal" tabindex="-1">
  <div class="modal-dialog">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="delete_mailbox">
        <input type="hidden" name="delete_mailbox_id" id="deleteMailboxId">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-trash me-2 text-danger"></i>Delete Mailbox</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <!--- One list per outcome. This was a single list describing a
               delete, shown whichever option was chosen, which made it wrong
               for a conversion: that keeps the mailbox, so most of what it
               named survives. --->
          <div id="deleteMailboxWarnDelete" class="alert alert-danger">
            <h5><i class="icon fas fa-exclamation-triangle"></i> Warning!</h5>
            <p>This will permanently delete the mailbox and remove the user from all systems:</p>
            <ul>
              <li>All email messages in the mailbox</li>
              <li>LDAP user account</li>
              <li>Encryption settings and certificates</li>
              <li>User portal settings</li>
              <li>Quarantine preferences</li>
              <li>Mailbox aliases pointing to this mailbox</li>
              <li>BCC rules referencing this address</li>
              <li>User mail filters (sieve rules)</li>
            </ul>
            <p class="mb-0"><strong>This action cannot be undone.</strong></p>
          </div>

          <div id="deleteMailboxWarnShared" class="alert alert-warning" style="display:none;">
            <h5><i class="icon fas fa-exchange-alt"></i> The mailbox stays, the person goes</h5>
            <p class="mb-1"><strong>Kept:</strong></p>
            <ul class="mb-2">
              <li>Every email message, at the same address</li>
              <li>Delivery, so new mail keeps arriving</li>
              <li>Mailbox aliases pointing to this mailbox</li>
              <li>BCC rules referencing this address</li>
            </ul>
            <p class="mb-1"><strong>Removed, because a shared mailbox has no user:</strong></p>
            <ul class="mb-2">
              <li>LDAP user account and their ability to log in</li>
              <li>Nextcloud account, files, calendar and contacts</li>
              <li>Encryption settings and certificates</li>
              <li>User mail filters (sieve rules)</li>
            </ul>
            <p class="mb-0"><small>Nobody can open it until you assign members under
            <strong>Email Server &gt; Shared Mailboxes</strong>.</small></p>
          </div>

          <!--- BCC map cascade warning - populated by AJAX on modal open --->
          <div id="deleteMailboxBccWarn" class="alert alert-warning" style="display:none;">
            <h5><i class="icon fas fa-exclamation-circle"></i> BCC map entries will also be deleted</h5>
            <p class="mb-0" id="deleteMailboxBccWarnText"></p>
          </div>

          <p>Are you sure you want to delete <strong id="deleteMailboxEmail"></strong>?</p>

          <!--- Two outcomes, not a checkbox.

               This used to be "Also delete all email messages from the server",
               and unticking it produced something with no name and no way back:
               the mailboxes row, the LDAP account, the recipient and
               user_settings were all deleted while the maildir stayed on disk
               with nothing referencing it. No row, no user, nothing listing it
               anywhere. Keeping someone's mail is a reasonable thing to want
               when they leave; leaving it somewhere nobody can reach is not.

               So the second outcome is the one people actually mean: the
               mailbox becomes shared, keeping every message, and colleagues are
               given access afterwards from Shared Mailboxes. Nobody has access
               until that is done, which is deliberate: it is one decision at a
               time, and the members page already exists to make it. --->
          <div class="mt-3">
            <div class="form-check mb-2">
              <input class="form-check-input" type="radio" name="delete_disposition" id="dispositionDelete" value="delete" checked>
              <label class="form-check-label" for="dispositionDelete">
                <strong>Delete the mailbox and all its messages</strong>
                <br><small class="text-danger"><i class="fas fa-exclamation-triangle me-1"></i>Everything is permanently removed from the mail server. This cannot be undone.</small>
              </label>
            </div>
            <div class="form-check">
              <input class="form-check-input" type="radio" name="delete_disposition" id="dispositionShared" value="shared">
              <label class="form-check-label" for="dispositionShared">
                <strong>Convert to a shared mailbox</strong>
                <br><small class="text-muted">Keeps every message at the same address, and it carries on receiving mail. The user's login is removed. Assign who can open it under <strong>Email Server &gt; Shared Mailboxes</strong>.</small>
              </label>
            </div>
          </div>

          <div id="dispositionSharedNote" class="alert alert-info py-2 mt-2" style="display:none;">
            <small>Until you add members, nobody will be able to open this mailbox. Nothing is lost in the
            meantime: the messages stay exactly where they are and new mail keeps arriving.</small>
          </div>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-danger" id="deleteMailboxSubmit">Delete Mailbox</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- SYNC NEXTCLOUD MAIL (#356). Posted by the row action; no form in the table cell. --->
<form method="post" action="view_mailboxes.cfm" id="syncNcMailForm">
  <input type="hidden" name="action" value="sync_nextcloud_mail">
  <input type="hidden" name="sync_mailbox_id" id="syncNcMailboxId">
</form>

<!--- ROTATE NC INTERNAL PASSWORD CONFIRMATION MODAL (#197 Phase 1) --->
<div class="modal fade" id="rotateNcPasswordModal" tabindex="-1">
  <div class="modal-dialog">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="rotate_nc_password">
        <input type="hidden" name="rotate_mailbox_id" id="rotateNcMailboxId">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-sync-alt me-2"></i>Rotate NC Internal Password</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>This regenerates the random local password stored in Nextcloud's <code>oc_users</code> table for <strong id="rotateNcMailboxEmail"></strong>.</p>
          <div class="alert alert-info mb-2">
            <p class="mb-1"><strong>What this affects:</strong></p>
            <ul class="mb-0">
              <li><strong>Nothing user-facing.</strong> NC Mail uses the &ldquo;Hermes System&rdquo; app password (Hermes <code>app_passwords</code>); CalDAV/CardDAV use user-generated app passwords. Neither depends on this credential.</li>
              <li>This is purely defense-in-depth &mdash; the rotation closes the back-channel risk where the user's login password could otherwise have been silently accepted by NC's DAV endpoint.</li>
            </ul>
          </div>
          <p class="mb-0"><small>The new value is random, never disclosed, and never displayed. There is nothing for the admin to copy or share.</small></p>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary"><i class="fas fa-sync-alt me-1"></i> Rotate</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- SEND MOBILE SETUP PROFILE CONFIRMATION MODAL (#224 Phase 2c) --->
<div class="modal fade" id="resendMobileSetupModal" tabindex="-1">
  <div class="modal-dialog">
    <div class="modal-content">
      <form method="post" action="view_mailboxes.cfm">
        <input type="hidden" name="action" value="resend_mobile_setup">
        <input type="hidden" name="mailbox_id" id="resendMobileSetupMailboxId">
        <div class="modal-header">
          <h5 class="modal-title"><i class="fas fa-mobile-alt me-2"></i>Send Mobile Setup Profile</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>This will email a one-time setup link to <strong id="resendMobileSetupEmail"></strong> with a signed Apple <code>.mobileconfig</code> profile that configures Mail, Calendar, and Contacts.</p>
          <div class="alert alert-info mb-2">
            <p class="mb-1"><strong>What this does:</strong></p>
            <ul class="mb-0">
              <li>Creates a fresh app password (visible to the user in <em>My App Passwords</em> as &ldquo;Mobile setup &lt;today's date&gt;&rdquo;).</li>
              <li>Generates and signs an iOS/macOS configuration profile with that password embedded.</li>
              <li>Emails the user a link &mdash; clicking it opens a page where they can scan a QR with their phone <em>or</em> download to install on the current device.</li>
            </ul>
          </div>
          <p class="mb-0"><small>The link expires in 30 minutes and works only once. Useful for non-technical users or anyone who can't sign in to the user portal themselves.</small></p>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary"><i class="fas fa-paper-plane me-1"></i> Send</button>
        </div>
      </form>
    </div>
  </div>
</div>

<!--- (Reset DAV Password modal removed in #197 Phase 1b — superseded
     by per-mailbox app password mgmt + automatic NC oc_authtoken
     mirroring. The "Manage App Passwords" row action handles all
     credential rotation now.) --->

      </div>
    </div>
  </main>

  <cfinclude template="./inc/main_footer.cfm" />

</div>

</body>

<script>
  // #226 Phase 2B: per-domain dept name lists from
  // SELECT DISTINCT mailboxes.department. Used by the Edit Mailbox
  // modal to populate the dept input's datalist (typeahead). Lucee
  // SerializeJSON uppercases struct keys but the keys are numeric
  // domain ids so no lower-casing needed; values preserve case.
  window.DEPT_OPTIONS_BY_DOMAIN = <cfoutput>#variables.deptOptionsByDomainJson#</cfoutput>;

  // Initialize DataTable
  // Columns shown in the details panel instead of the row: S/MIME, PGP,
  // Send As, Delegates, 2FA, Policy, Notifications, Train Bayes, Download
  // Msgs, PDF / S/MIME / PGP Encrypt, Sign All, S/MIME Cert, PGP Keyring,
  // Nextcloud.
  var MB_DETAIL_COLS = [1, 2, 4, 5, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22];

  $(document).ready(function() {
    var mbQuery = new URLSearchParams(window.location.search).get('q');
    var table = $('#mailboxesTable').DataTable({
      "stateSaveParams": function (settings, data) {
        if (mbQuery && data && data.search) { data.search.search = ''; }
      },
      // 0 Actions, 1 S/MIME, 2 PGP, 3 Email, 4 Send As, 5 Delegates,
      // 6 Display Name, 7 Domain, then the rest. Send As and later
      // Delegates were inserted after Email, each shifting every index after
      // it; the filters below moved with them. stateSave persists the sort by index, but DataTables
      // discards a saved state whose column COUNT differs and this table has
      // gone 21 -> 22 -> 23 (Mail Delivery) -> 24 (Delegates), so old state is dropped on its
      // own each time a column is added.
      "order": [[3, "asc"]],
      "pageLength": 25,
      "stateSave": true,
      // Visible: Actions, Email, Display Name, Domain, Mail Delivery, Quota,
      // Auth, Status. The rest stay in the table but hidden and are shown in
      // the row's details panel (chevron in Actions), so the column filters
      // and search still work on them.
      // A saved state from before this change would restore every column as
      // visible, so saved visibility is ignored and the defaults always win.
      "stateLoadParams": function (settings, data) {
        if (data && data.columns) {
          data.columns.forEach(function (c) { delete c.visible; });
        }
      },
      "columnDefs": [
        // Send As and Delegates hold chips, not a sortable scalar.
        { "orderable": false, "targets": [0, 1, 2, 4, 5] },
        { "visible": false, "targets": MB_DETAIL_COLS }
      ]
    });

    // view_mailboxes.cfm?q=<address> (links from Mailbox Rules > Redirects
    // and Forwards, #414): open with the table searched for that mailbox.
    // stateSaveParams below keeps that search out of the saved state, so
    // the next plain visit is not still filtered.
    if (mbQuery) {
      table.search(mbQuery).draw();
    }

    // Row details: the hidden columns as label / value pairs, built from the
    // cells the server rendered, so chips, badges and buttons look the same
    // as they did as columns.
    $('#mailboxesTable tbody').on('click', '.mb-toggle-details', function () {
      var tr = $(this).closest('tr');
      var row = table.row(tr);
      var icon = $(this).find('i');
      if (row.child.isShown()) {
        row.child.hide();
        tr.removeClass('shown');
        icon.removeClass('fa-chevron-up').addClass('fa-chevron-down');
        return;
      }
      var $dl = $('<dl class="row mb-0">');
      MB_DETAIL_COLS.forEach(function (idx) {
        var label = $(table.column(idx).header()).text();
        var cell = table.cell(row.index(), idx).node();
        $dl.append($('<dt class="col-sm-3 col-lg-2">').text(label));
        $dl.append($('<dd class="col-sm-9 col-lg-4">').html(cell ? cell.innerHTML : ''));
      });
      row.child($('<div class="p-3 bg-light">').append($dl)).show();
      tr.addClass('shown');
      icon.removeClass('fa-chevron-down').addClass('fa-chevron-up');
    });

    // Domain filter dropdown (column 7 = Domain)
    $('#domainFilter').on('change', function() {
      var val = $(this).val();
      table.column(7).search(val ? '^' + $.fn.dataTable.util.escapeRegex(val) + '$' : '', true, false).draw();
    });

    // Delivery filter (column 8 = Mail Delivery). Matches the cell's
    // data-search attribute, not its markup, for the reason given on the cell
    // itself. Start-anchored so "Local" cannot match inside a routed hostname.
    $('#deliveryFilter').on('change', function() {
      var v = $(this).val();
      table.column(8).search(v ? '^' + $.fn.dataTable.util.escapeRegex(v) : '', true, false).draw();
    });

    // stateSave restores the per-column searches but knows nothing about the
    // two dropdowns above the table, so returning to this page after setting
    // a filter brought the list back still filtered while both selects read
    // "All" - rows missing with nothing on screen to say why. Put the
    // controls back in step with the state DataTables restored, and if a
    // restored term matches no option any more, drop it rather than leave the
    // list filtered by something unreachable.
    [[7, $('#domainFilter')], [8, $('#deliveryFilter')]].forEach(function (pair) {
      var colIdx = pair[0], $sel = pair[1], term = table.column(colIdx).search();
      if (!term) { return; }
      // The Delivery select is only rendered when more than one state exists,
      // so a saved term can outlive the control that set it. Leaving it
      // applied would hide rows with nothing on screen to explain why.
      if (!$sel.length) { table.column(colIdx).search('').draw(); return; }
      var val = term.replace(/^\^/, '').replace(/\$$/, '').replace(/\\(.)/g, '$1');
      var match = false;
      $sel.find('option').each(function () { if (this.value === val) { match = true; } });
      if (match) { $sel.val(val); } else { table.column(colIdx).search('').draw(); }
    });

    // Column filters row (#359). Option values are the regexes themselves, so
    // a restored search is matched against them verbatim.
    table.column(12).data().unique().sort().each(function (v) {
      var txt = $('<div>').html(v).text().trim();
      if (txt.length) {
        var esc = txt.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        $('#fltPolicy').append($('<option>').val('^\\s*' + esc + '\\s*$').text(txt));
      }
    });
    $('.mb-filter').each(function () {
      var $sel = $(this), colIdx = $sel.data('col'), term = table.column(colIdx).search();
      if (!term) { return; }
      var match = false;
      $sel.find('option').each(function () { if (this.value === term) { match = true; } });
      if (match) { $sel.val(term); } else { table.column(colIdx).search('').draw(); }
    });
    $('.mb-filter').on('change', function () {
      table.column($(this).data('col')).search(this.value, true, false).draw();
    });
    $('#fltReset').on('click', function () {
      $('.mb-filter, #domainFilter, #deliveryFilter').val('');
      table.columns().search('').draw();
    });

    // The button says what it will do, because the two outcomes are not
    // equally destructive and the label is the last thing read before clicking.
    $('input[name="delete_disposition"]').on('change', function() {
      var shared = $(this).val() === 'shared';
      $('#dispositionSharedNote').toggle(shared);
      $('#deleteMailboxWarnDelete').toggle(!shared);
      $('#deleteMailboxWarnShared').toggle(shared);
      $('#deleteMailboxSubmit')
        .toggleClass('btn-danger', !shared)
        .toggleClass('btn-warning', shared)
        .text(shared ? 'Convert to Shared Mailbox' : 'Delete Mailbox');
    });

    // Reset to the safe-to-read default each time the dialog opens, or it
    // reopens showing the previous mailbox's choice.
    $('#deleteMailboxModal').on('show.bs.modal', function() {
      $('#dispositionDelete').prop('checked', true).trigger('change');
    });

    // Initialize Tom Select for the edit-mailbox timezone dropdown
    if (typeof TomSelect !== 'undefined' && document.getElementById('editTimezone')) {
      window.editTimezoneTS = new TomSelect('#editTimezone', {
        create: false,
        sortField: { field: 'text', direction: 'asc' },
        maxOptions: 1000
      });
    }
  });

  var editTimezoneTS = null;

  // Load Edit Options modal via AJAX
  function loadEditModal(mailboxId) {
    $.post('./inc/get_mailbox_json.cfm', { id: mailboxId }, function(data) {
      try {
        var mb = (typeof data === 'string') ? JSON.parse(data) : data;
        if (mb.error) { alert('Error: ' + mb.error); return; }
        $('#editMailboxId').val(mb.id);
        $('#editEmail').val(mb.username);
        $('#editDisplayName').val(mb.name);
        $('#editFirstName').val(mb.first_name || '');
        $('#editLastName').val(mb.last_name || '');
        $('#editTitle').val(mb.title || '');
        $('#editPhone').val(mb.phone || '');
        $('#editMobile').val(mb.mobile || '');
        $('#editDepartment').val(mb.department || '');
        // #226 Phase 2B: populate the dept datalist with this
        // mailbox's domain depts. Free-text input still - admin can
        // type a new dept name or pick an existing one.
        (function () {
          var dl = document.getElementById('editDeptDataList');
          if (!dl) return;
          dl.innerHTML = '';
          var opts = (window.DEPT_OPTIONS_BY_DOMAIN || {})[String(mb.domain_id)] || [];
          opts.forEach(function (d) {
              var o = document.createElement('option');
              o.value = d;
              dl.appendChild(o);
          });
        })();
        $('#editQuotaGb').val(mb.quota_gb);
        $('#editActive').val(mb.active);
        $('#editPolicy').val(mb.policy_id);
        $('#editReports').val(mb.report_enabled);
        $('#editTrainBayes').val(mb.train_bayes);
        $('#editDownloadMsg').val(mb.download_msg);
        $('#editNextcloud').val(mb.nextcloud_enabled || '0');
        editNextcloudOriginal = String(mb.nextcloud_enabled || '0');
        $('#editNextcloudHint').hide();
        $('#editNextcloudDeleteGroup').hide();
        $('#editEnforceMfa').val(mb.enforce_mfa || '0');
        $('#ncKeepAccount').prop('checked', true);
        if (editTimezoneTS) {
          editTimezoneTS.setValue(mb.timezone || '');
        } else {
          $('#editTimezone').val(mb.timezone || '');
        }
        $('#editAuthType').val(mb.auth_type === 'remote' ? 'Remote' : 'Local');
        // Show password field only for local auth
        if (mb.auth_type === 'local') {
          $('#editPasswordGroup').show();
        } else {
          $('#editPasswordGroup').hide();
        }
        $('#editPasswordInput').val('');
        $('#editTogglePasswordIcon').removeClass('fa-eye-slash').addClass('fa-eye');
        $('#editPasswordInput').attr('type', 'password');
        new bootstrap.Modal(document.getElementById('editMailboxModal')).show();
      } catch(e) { alert('Error loading mailbox data.'); }
    });
  }

  // Generate random password (16 chars, alphanumeric only)
  function generatePassword(length) {
    var chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    var password = '';
    var array = new Uint32Array(length);
    window.crypto.getRandomValues(array);
    for (var i = 0; i < length; i++) {
      password += chars[array[i] % chars.length];
    }
    return password;
  }

  // Edit modal: generate password
  function generateEditPassword() {
    var pwd = generatePassword(16);
    $('#editPasswordInput').val(pwd).attr('type', 'text');
    $('#editTogglePasswordIcon').removeClass('fa-eye').addClass('fa-eye-slash');
  }

  // Edit modal: toggle password visibility
  function toggleEditPassword() {
    var input = $('#editPasswordInput');
    var icon = $('#editTogglePasswordIcon');
    if (input.attr('type') === 'password') {
      input.attr('type', 'text');
      icon.removeClass('fa-eye').addClass('fa-eye-slash');
    } else {
      input.attr('type', 'password');
      icon.removeClass('fa-eye-slash').addClass('fa-eye');
    }
  }

  // Load Edit Encryption modal
  function loadEncryptionModal(mailboxId, email) {
    $('#encMailboxId').val(mailboxId);
    $('#encRecipientEmail').val(email);
    $('#encEmailDisplay').text(email);
    new bootstrap.Modal(document.getElementById('editEncryptionModal')).show();
  }

  // Load Send As modal. Rebuilds the TomSelect each time so the option
  // list reflects the domain of the mailbox actually being edited.
  var saTomSelect = null;
  function loadSendAsModal(mailboxId, email) {
    $('#saMailboxId').val(mailboxId);
    $('#saMailboxLabel').text(email);
    $('#saEmptyNotice').hide();

    if (saTomSelect) { saTomSelect.destroy(); saTomSelect = null; }
    $('#saAddresses').empty();

    $.post('./inc/get_mailbox_send_as_json.cfm', { id: mailboxId }, function(data) {
      if (typeof data === 'string') { data = JSON.parse(data); }
      if (data.error) { alert('Could not load Send As settings: ' + data.error); return; }

      var available = data.available || [];
      var granted = data.granted || [];

      available.forEach(function(addr) {
        $('#saAddresses').append($('<option>').attr('value', addr).text(addr));
      });

      // Same guard the timezone picker above uses. Without TomSelect the
      // plain multi-select still submits correctly, it is just less pleasant.
      if (typeof TomSelect !== 'undefined') {
        saTomSelect = new TomSelect('#saAddresses', {
          plugins: ['remove_button'],
          placeholder: 'Type to search aliases...'
        });
      }

      // Only preselect grants that are still in the available set, so a
      // stale row cannot show as a value the admin has no way to explain.
      granted.forEach(function(addr) {
        if (available.indexOf(addr) === -1) { return; }
        if (saTomSelect) {
          saTomSelect.addItem(addr, true);
        } else {
          $('#saAddresses option[value="' + addr + '"]').prop('selected', true);
        }
      });

      if (available.length === 0) { $('#saEmptyNotice').show(); }

      new bootstrap.Modal(document.getElementById('sendAsModal')).show();
    });
  }

  // Delegates modal (#427). Rows carry d_N / fa_N / sa_N; row_count tells
  // the handler how far to look.
  var dlgRowIdx = 0;
  var dlgSharing = true;
  function appendDelegateRow(user, fa, sa) {
    dlgRowIdx++;
    var i = dlgRowIdx;
    var faDisabled = (!dlgSharing && !fa) ? ' disabled' : '';
    var $tr = $('<tr>').attr('data-user', user);
    $tr.append($('<td>').text(user).append($('<input type="hidden">').attr('name', 'd_' + i).val(user)));
    $tr.append('<td class="text-center"><input class="form-check-input" type="checkbox" name="fa_' + i + '" value="1"' + (fa ? ' checked' : '') + faDisabled + '></td>');
    $tr.append('<td class="text-center"><input class="form-check-input" type="checkbox" name="sa_' + i + '" value="1"' + (sa ? ' checked' : '') + '></td>');
    $tr.append('<td class="text-end"><button type="button" class="btn btn-sm btn-outline-danger" title="Remove on save"><i class="fas fa-times"></i></button></td>');
    $tr.find('button').on('click', function() {
      $tr.find('input[type=checkbox]').prop('checked', false);
      $tr.addClass('text-decoration-line-through text-muted');
    });
    $('#dlgRows').append($tr);
    $('#dlgRowCount').val(dlgRowIdx);
    $('#dlgNone').hide();
    $('#dlgAddSelect option').filter(function() { return this.value === user; }).remove();
  }
  function addDelegateRow() {
    var user = $('#dlgAddSelect').val();
    if (!user) { return; }
    // New rows default to both rights; untick what is not wanted.
    appendDelegateRow(user, dlgSharing, true);
  }
  function rebuildDelegates() {
    $('#dlgAction').val('rebuild_mailbox_delegates');
    $('#dlgForm').trigger('submit');
  }
  function loadDelegatesModal(mailboxId) {
    $('#dlgOwnerId').val(mailboxId);
    $('#dlgAction').val('save_mailbox_delegates');
    $('#dlgRows').empty();
    $('#dlgAddSelect').empty();
    dlgRowIdx = 0;
    $('#dlgRowCount').val(0);

    $.post('./inc/get_mailbox_delegates_json.cfm', { id: mailboxId }, function(data) {
      if (typeof data === 'string') { data = JSON.parse(data); }
      if (data.error) { alert('Could not load delegates: ' + data.error); return; }

      dlgSharing = !!data.sharing;
      $('#dlgOwnerLabel').text(data.username);
      $('#dlgSharingOff').toggle(!dlgSharing);

      // Grouped by domain, this mailbox's domain first (#436), so a mailbox
      // on another domain is easy to tell apart.
      $('#dlgAddSelect').append($('<option value="">').text('Select a mailbox...'));
      var dlgGroups = {};
      (data.candidates || []).forEach(function(c) {
        var dom = c.domain || '';
        if (!dlgGroups[dom]) {
          var label = (dom === data.domain) ? dom + ' (this mailbox\'s domain)' : dom + ' (other domain)';
          dlgGroups[dom] = $('<optgroup>').attr('label', label);
          $('#dlgAddSelect').append(dlgGroups[dom]);
        }
        dlgGroups[dom].append($('<option>').attr('value', c.user).text(c.name ? c.user + ' (' + c.name + ')' : c.user));
      });

      var delegates = data.delegates || [];
      delegates.forEach(function(d) { appendDelegateRow(d.user, d.fa === 1, d.sa === 1); });
      $('#dlgNone').toggle(delegates.length === 0);
      $('#dlgRebuildBtn').toggle(delegates.length > 0);

      new bootstrap.Modal(document.getElementById('delegatesModal')).show();
    });
  }

  // Load Reset 2FA Devices modal (#225 Phase 1.5)
  function loadAccessControlModal(mailboxId, email, ldapUsername) {
    $('#acMailboxId').val(mailboxId);
    $('#acRecipientEmail').val(email);
    $('#acLdapUsername').val(ldapUsername || email);
    $('#acRecipientLabel').text(email);
    new bootstrap.Modal(document.getElementById('accessControlModal')).show();
  }

  // Show hint when enabling Nextcloud on an existing mailbox
  var editNextcloudOriginal = '0';
  $('#editNextcloud').on('change', function() {
    if ($(this).val() === '1' && editNextcloudOriginal === '0') {
      $('#editNextcloudHint').show();
      $('#editNextcloudDeleteGroup').hide();
    } else if ($(this).val() === '0' && editNextcloudOriginal === '1') {
      $('#editNextcloudHint').hide();
      $('#editNextcloudDeleteGroup').show();
    } else {
      $('#editNextcloudHint').hide();
      $('#editNextcloudDeleteGroup').hide();
    }
  });

  // Confirm delete
  function confirmDelete(mailboxId, email) {
    $('#deleteMailboxId').val(mailboxId);
    $('#deleteMailboxEmail').text(email);
    // Hide/reset the BCC warning before fetching fresh count
    $('#deleteMailboxBccWarn').hide();
    $('#deleteMailboxBccWarnText').text('');
    $.post('./inc/get_mailbox_bcc_count.cfm', { mailbox_id: mailboxId }, function(data) {
      try {
        var r = (typeof data === 'string') ? JSON.parse(data) : data;
        if (r && r.count > 0) {
          var parts = [];
          if (r.as_address > 0) parts.push(r.as_address + ' rule(s) where this mailbox is the watched address');
          if (r.as_target > 0)  parts.push(r.as_target  + ' rule(s) where this mailbox is the BCC destination');
          var text = 'Deleting this mailbox will also remove ' + r.count + ' BCC map entr' + (r.count === 1 ? 'y' : 'ies') + ': ' + parts.join(', ') + '.';
          $('#deleteMailboxBccWarnText').text(text);
          $('#deleteMailboxBccWarn').show();
        }
      } catch(e) { /* silent - modal still works without warning */ }
    }, 'json');
    new bootstrap.Modal(document.getElementById('deleteMailboxModal')).show();
  }

  // Confirm rotate NC internal password (#197 Phase 1)
  function syncNextcloudMail(mailboxId) {
    $('#syncNcMailboxId').val(mailboxId);
    $('#syncNcMailForm').submit();
  }

  function confirmRotateNcPassword(mailboxId, email) {
    $('#rotateNcMailboxId').val(mailboxId);
    $('#rotateNcMailboxEmail').text(email);
    new bootstrap.Modal(document.getElementById('rotateNcPasswordModal')).show();
  }

  // Confirm resend mobile setup profile (#224 Phase 2c)
  function confirmResendMobileSetup(mailboxId, email) {
    $('#resendMobileSetupMailboxId').val(mailboxId);
    $('#resendMobileSetupEmail').text(email);
    new bootstrap.Modal(document.getElementById('resendMobileSetupModal')).show();
  }
</script>

</html>
