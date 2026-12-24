<!---
SETUP DEVICES - OUTLOOK: MICROSOFT CLOUD WARNING (#417)

Shown on every Outlook (Windows) page. The new Outlook, and Outlook's
automatic account setup, can add an IMAP account by syncing it through
Microsoft's data centers: Microsoft then holds a copy of the user's mail,
calendar and contacts and signs in to this server with the app password.
Manual IMAP setup in classic Outlook connects directly and is the only path
the wizard recommends.
Microsoft's description: support.microsoft.com, "Sync your account in Outlook
to the Microsoft Cloud".
--->
<div class="alert alert-danger border-danger border-2 mb-3" role="alert">
  <h4 class="alert-heading"><i class="icon fas fa-cloud"></i> Do not let Outlook sync this account to the Microsoft cloud</h4>
  <p>If Outlook shows <strong>Sync your IMAP account</strong>, or says your email will be synced or saved to the <strong>Microsoft Cloud</strong>, click <strong>Cancel</strong>. The new Outlook does this, and so can Outlook's automatic account setup.</p>
  <p class="mb-2"><strong>What syncing to the Microsoft cloud means:</strong></p>
  <ul class="mb-2">
    <li>A copy of your <strong>email, calendar and contacts</strong> is kept in <strong>Microsoft's data centers</strong>, outside this server.</li>
    <li>Microsoft's servers, not your computer, sign in to this server with your app password, so Microsoft holds that password.</li>
    <li>Your mail is then also subject to Microsoft's terms and privacy policy, and may break your organization's rules on where its mail may be stored. Ask your administrator if you are not sure.</li>
  </ul>
  <p class="mb-0"><strong>Already clicked Continue?</strong> In Outlook, remove the account and choose <strong>Remove from all devices</strong> (that also removes Microsoft's copy), then revoke the app password in <a href="view_app_passwords.cfm" class="alert-link">My App Passwords</a> and start this setup again.</p>
</div>
