<!---
SETUP DEVICES - OUTLOOK (MAC) RESULT (v261214)

Shown once after inc/setup_outlook_action.cfm (platform=mac). Reads
session.outlookMacSetup (app password plaintext, label) and clears it on this
render: a refresh or a later visit shows "start again" instead of the
password. Same pattern as inc/setup_outlook_result.cfm.
--->

<cfif NOT StructKeyExists(session, "outlookMacSetup") OR NOT IsStruct(session.outlookMacSetup)>
  <div class="alert alert-info">
    <h5><i class="icon fas fa-info-circle"></i> Nothing to show</h5>
    <p class="mb-2">The app password is shown only once, right after it is created. If you did not copy it, revoke it in <a href="view_app_passwords.cfm">My App Passwords</a> and start again.</p>
    <a href="setup_devices.cfm?device=outlook-mac" class="btn btn-primary btn-sm">Set up Outlook for Mac</a>
  </div>
  <cfexit method="exitTemplate">
</cfif>

<cfset os = session.outlookMacSetup>
<cfset StructDelete(session, "outlookMacSetup")>

<cfquery name="getOutlookMacResultHost" datasource="hermes">
    SELECT value2 FROM parameters2
    WHERE module = 'console' AND parameter = 'console.host'
</cfquery>
<cfset mailHost = (getOutlookMacResultHost.recordcount GTE 1 AND Trim(getOutlookMacResultHost.value2) NEQ "") ? Trim(getOutlookMacResultHost.value2) : cgi.http_host>
<cfset davBaseUrl = "https://#mailHost#/nc/remote.php/dav/">

<cfoutput>
<div class="row mb-3">
  <div class="col-12">
    <a href="setup_devices.cfm" class="btn btn-link p-0 mb-2"><i class="fas fa-arrow-left"></i> Pick a different device</a>

    <div class="callout callout-warning">
      <h4><i class="fa fa-key"></i>&nbsp;&nbsp;Your app password for #encodeForHTML(os.label)#</h4>
      <p><strong>Copy it now.</strong> It is shown only once: after you leave or refresh this page it cannot be shown again, not even by an administrator. You will paste it into Outlook, Calendar and Contacts.</p>
      <div class="input-group" style="max-width: 600px;">
        <input type="text" id="osPassword" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(os.plain)#">
        <button type="button" class="btn btn-primary" onclick="osCopy('osPassword', this)"><i class="fa fa-copy"></i>&nbsp;&nbsp;Copy</button>
      </div>
    </div>

    <cfinclude template="setup_outlook_mac_cloud_warning.cfm">

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 1: Email in Outlook (set up by hand)</h3></div>
      <div class="card-body">
        <p>Outlook for Mac does not find the server settings by itself, so enter them by hand.</p>
        <ol>
          <li>In Outlook, go to <strong>Outlook</strong> &rarr; <strong>Settings</strong> &rarr; <strong>Accounts</strong> &rarr; <strong>+</strong> &rarr; <strong>Add Account</strong>.</li>
          <li>Enter your email address, <strong>#encodeForHTML(session.email)#</strong>, and click <strong>Continue</strong>.</li>
          <li>In <strong>Choose the provider</strong>, click <strong>IMAP</strong>.</li>
          <li>When Outlook asks you to sign in for a better experience with the Microsoft cloud, choose <strong>Sync directly with IMAP</strong>.</li>
          <li>On the server settings page, enter your email address as the IMAP and SMTP username, the app password above as both passwords, and the settings below with <strong>Use SSL to connect</strong> ticked for both. Then click <strong>Add Account</strong>.</li>
        </ol>
        <div class="input-group mb-2" style="max-width: 600px;">
          <span class="input-group-text">Server</span>
          <input type="text" id="osHost" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(mailHost)#">
          <button type="button" class="btn btn-outline-secondary" onclick="osCopy('osHost', this)"><i class="fa fa-copy"></i></button>
        </div>
        <div class="input-group mb-2" style="max-width: 600px;">
          <span class="input-group-text">Username</span>
          <input type="text" id="osUser" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(session.email)#">
          <button type="button" class="btn btn-outline-secondary" onclick="osCopy('osUser', this)"><i class="fa fa-copy"></i></button>
        </div>
        <table class="table table-sm mb-2" style="max-width: 600px;">
          <thead><tr><th></th><th>Server</th><th>Port</th><th>Use SSL to connect</th></tr></thead>
          <tbody>
            <tr><td>IMAP Incoming Server</td><td>the server above</td><td>993</td><td>ticked</td></tr>
            <tr><td>SMTP Outgoing Server</td><td>the server above</td><td>465</td><td>ticked</td></tr>
          </tbody>
        </table>
        <p class="mb-0 text-muted"><small>If Outlook cannot connect even with the right password, ask your administrator to set the mail server's TLS profile to <strong>Intermediate (TLS 1.2+)</strong>: some macOS versions have trouble with TLS 1.3 only.</small></p>
      </div>
    </div>

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 2: Calendar in the Mac's Calendar app</h3></div>
      <div class="card-body">
        <ol>
          <li>Open <strong>Calendar</strong> &rarr; <strong>Settings</strong> &rarr; <strong>Accounts</strong> &rarr; <strong>+</strong>.</li>
          <li>Choose <strong>Other CalDAV Account</strong>.</li>
          <li>Account Type: <strong>Manual</strong>. Enter the username and the app password above, and this Server Address:</li>
        </ol>
        <div class="input-group mb-2" style="max-width: 600px;">
          <span class="input-group-text">Server Address</span>
          <input type="text" id="osDav" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(davBaseUrl)#">
          <button type="button" class="btn btn-outline-secondary" onclick="osCopy('osDav', this)"><i class="fa fa-copy"></i></button>
        </div>
        <p class="mb-0">Click <strong>Sign In</strong>. Calendar finds all your calendars, including ones shared with you.</p>
      </div>
    </div>

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 3: Contacts in the Mac's Contacts app</h3></div>
      <div class="card-body">
        <ol>
          <li>Open <strong>Contacts</strong> &rarr; <strong>Settings</strong> &rarr; <strong>Accounts</strong> &rarr; <strong>+</strong>.</li>
          <li>Choose <strong>Other Contacts Account</strong>.</li>
          <li>Account Type: <strong>CardDAV</strong>. Enter the username and the app password above, and the same Server Address as in Step 2.</li>
          <li>Click <strong>Sign In</strong>. Contacts finds all your address books.</li>
        </ol>
        <p class="mb-0 text-muted"><small>Revoking this app password in <a href="view_app_passwords.cfm">My App Passwords</a> stops email, calendar and contacts on this Mac at once.</small></p>
      </div>
    </div>

  </div>
</div>
</cfoutput>

<script>
function osCopy(id, btn) {
  var fld = document.getElementById(id);
  fld.select();
  fld.setSelectionRange(0, 99999);
  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(fld.value);
  } else {
    document.execCommand('copy');
  }
  if (btn) {
    var old = btn.innerHTML;
    btn.innerHTML = '<i class="fa fa-check"></i>';
    setTimeout(function() { btn.innerHTML = old; }, 1500);
  }
}
</script>
