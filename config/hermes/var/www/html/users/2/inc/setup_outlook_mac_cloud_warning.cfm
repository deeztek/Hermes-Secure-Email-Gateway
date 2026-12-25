<!---
SETUP DEVICES - OUTLOOK (MAC): MICROSOFT CLOUD WARNING

Shown on both Outlook for Mac pages. After Choose the provider > IMAP,
Outlook for Mac asks the user to sign in "for a better experience", which
syncs the IMAP account through Microsoft's data centers; the other choice is
"Sync directly with IMAP" (seen on a Mac 2026-12-25). Same consequences as
on Windows: Microsoft holds a copy of the mail and signs in here with the
app password.
--->
<div class="alert alert-danger border-danger border-2 mb-3" role="alert">
  <h4 class="alert-heading"><i class="icon fas fa-cloud"></i> Do not let Outlook sync this account to the Microsoft cloud</h4>
  <p>After you choose <strong>IMAP</strong>, Outlook asks you to sign in for a better experience with the <strong>Microsoft cloud</strong>. Do not do that: choose <strong>Sync directly with IMAP</strong>.</p>
  <p class="mb-2"><strong>What syncing to the Microsoft cloud means:</strong></p>
  <ul class="mb-2">
    <li>A copy of your <strong>email</strong> is kept in <strong>Microsoft's data centers</strong>, outside this server.</li>
    <li>Microsoft's servers, not your Mac, sign in to this server with your app password, so Microsoft holds that password.</li>
    <li>Your mail is then also subject to Microsoft's terms and privacy policy, and may break your organization's rules on where its mail may be stored. Ask your administrator if you are not sure.</li>
  </ul>
  <p class="mb-0"><strong>Already chose the Microsoft cloud?</strong> In Outlook, remove the account (<strong>Outlook</strong> &rarr; <strong>Settings</strong> &rarr; <strong>Accounts</strong>, select it, click <strong>-</strong>), then revoke the app password in <a href="view_app_passwords.cfm" class="alert-link">My App Passwords</a> and start this setup again.</p>
</div>
