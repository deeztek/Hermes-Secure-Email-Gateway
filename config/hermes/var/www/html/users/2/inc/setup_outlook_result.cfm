<!---
SETUP DEVICES - OUTLOOK (WINDOWS) RESULT (#417)

Shown once after inc/setup_outlook_action.cfm. Reads session.outlookSetup
(app password plaintext, label, calendars and address books) and clears it
on this render: a refresh or a later visit shows "start again" instead of
the password.
--->

<cfif NOT StructKeyExists(session, "outlookSetup") OR NOT IsStruct(session.outlookSetup)>
  <div class="alert alert-info">
    <h5><i class="icon fas fa-info-circle"></i> Nothing to show</h5>
    <p class="mb-2">The app password is shown only once, right after it is created. If you did not copy it, revoke it in <a href="view_app_passwords.cfm">My App Passwords</a> and start again.</p>
    <a href="setup_devices.cfm?device=outlook" class="btn btn-primary btn-sm">Set up Outlook</a>
  </div>
  <cfexit method="exitTemplate">
</cfif>

<cfset os = session.outlookSetup>
<cfset StructDelete(session, "outlookSetup")>

<cfquery name="getOutlookResultHost" datasource="hermes">
    SELECT value2 FROM parameters2
    WHERE module = 'console' AND parameter = 'console.host'
</cfquery>
<cfset mailHost = (getOutlookResultHost.recordcount GTE 1 AND Trim(getOutlookResultHost.value2) NEQ "") ? Trim(getOutlookResultHost.value2) : cgi.http_host>
<cfset davBaseUrl = "https://#mailHost#/nc/remote.php/dav/">

<cfset calendars = StructKeyExists(os.collections, "calendars") ? os.collections.calendars : []>
<cfset addressbooks = StructKeyExists(os.collections, "addressbooks") ? os.collections.addressbooks : []>
<cfset profileCount = 0>
<cfloop array="#calendars#" index="c">
  <cfset profileCount = profileCount + (c.events ? 1 : 0) + (c.tasks ? 1 : 0)>
</cfloop>
<cfset profileCount = profileCount + ArrayLen(addressbooks)>

<!--- Profiles file (phase 2): also gives the per-row folder names, unique
     across kinds, that Step 3 shows. --->
<cfset cdspXml = "">
<cfset outlookFolders = {}>
<cfif os.listOk AND profileCount GT 0>
  <cfinclude template="outlook_cdsp_profiles.cfm">
</cfif>
<cfset folderCell = function(key, kindWord) {
    if (!StructKeyExists(outlookFolders, key)) { return "a " & kindWord & " folder"; }
    var f = outlookFolders[key];
    if (f.isMain) { return "<strong>" & encodeForHTML(f.folder) & "</strong> <small class=""text-muted"">(Outlook's own)</small>"; }
    return "New " & LCase(kindWord) & " folder named <strong>" & encodeForHTML(f.folder) & "</strong> <small class=""text-muted"">(Outlook shows it as " & encodeForHTML(f.folder) & " (This computer only))</small>";
}>

<cfoutput>
<div class="row mb-3">
  <div class="col-12">
    <a href="setup_devices.cfm" class="btn btn-link p-0 mb-2"><i class="fas fa-arrow-left"></i> Pick a different device</a>

    <div class="callout callout-warning">
      <h4><i class="fa fa-key"></i>&nbsp;&nbsp;Your app password for #encodeForHTML(os.label)#</h4>
      <p><strong>Copy it now.</strong> It is shown only once: after you leave or refresh this page it cannot be shown again, not even by an administrator. You will paste it into Outlook and into CalDAV Synchronizer.</p>
      <div class="input-group" style="max-width: 600px;">
        <input type="text" id="osPassword" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(os.plain)#">
        <button type="button" class="btn btn-primary" onclick="osCopy('osPassword', this)"><i class="fa fa-copy"></i>&nbsp;&nbsp;Copy</button>
      </div>
    </div>

    <cfinclude template="setup_outlook_cloud_warning.cfm">

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 1: Email (set up by hand)</h3></div>
      <div class="card-body">
        <p>Set the account up by hand. Outlook's automatic setup can hand your account to the Microsoft cloud, so do not use it.</p>
        <ol>
          <li>Outlook shows <strong>Add account</strong> by itself the first time it starts. Otherwise go to <strong>File</strong> &rarr; <strong>Add Account</strong>.</li>
          <li>Enter your email address, <strong>#encodeForHTML(session.email)#</strong>.</li>
          <li>Click <strong>Advanced options</strong> and tick <strong>Let me set up my account manually</strong>. Then click <strong>Connect</strong>.</li>
          <li>Choose <strong>IMAP</strong>.</li>
          <li>Enter the settings below, leave <strong>Secure Password Authentication (SPA)</strong> unticked, and click <strong>Next</strong>.</li>
          <li>When it asks for a password, paste the app password above and click <strong>Connect</strong>.</li>
        </ol>
        <div class="input-group mb-2" style="max-width: 600px;">
          <span class="input-group-text">Server</span>
          <input type="text" id="osHost" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(mailHost)#">
          <button type="button" class="btn btn-outline-secondary" onclick="osCopy('osHost', this)"><i class="fa fa-copy"></i></button>
        </div>
        <table class="table table-sm mb-2" style="max-width: 600px;">
          <thead><tr><th></th><th>Server</th><th>Port</th><th>Encryption method</th></tr></thead>
          <tbody>
            <tr><td>Incoming mail</td><td>the server above</td><td>993</td><td>SSL/TLS</td></tr>
            <tr><td>Outgoing mail</td><td>the server above</td><td>587</td><td>STARTTLS</td></tr>
          </tbody>
        </table>
        <p class="mb-2 text-muted"><small>If Outlook fills in other server names, such as <code>imap.</code> or <code>smtp.</code> followed by your domain, replace them. Outgoing also works on port 465 with SSL/TLS.</small></p>
        <p class="mb-0 mt-2"><strong>Large mailbox?</strong> Outlook copies the whole mailbox to this computer and gets slow and unreliable when it is very large. In <strong>File</strong> &gt; <strong>Account Settings</strong> &gt; <strong>Account Settings</strong>, double-click your account and set <strong>Keep mail offline for</strong> to 12 months or less. Older mail stays on the server and in webmail.</p>
      </div>
    </div>

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 2: Install CalDAV Synchronizer</h3></div>
      <div class="card-body">
        <ol class="mb-0">
          <li>Close Outlook.</li>
          <li>Download CalDAV Synchronizer from its official site, <a href="https://caldavsynchronizer.org/" target="_blank" rel="noopener">caldavsynchronizer.org</a> (<strong>Download</strong>), unzip it and run the installer. It is free and needs .NET Framework 4.8, which current Windows already has.</li>
          <li>Open Outlook again. The ribbon now has a <strong>Caldav Synchronizer</strong> section.</li>
        </ol>
      </div>
    </div>

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 3: Your calendars and address books</h3></div>
      <div class="card-body">
<cfif NOT os.listOk>
        <div class="alert alert-info mb-0">Your calendars and address books could not be listed here. That is fine: in Step 4, <strong>Test or discover settings</strong> shows the same list.</div>
<cfelseif profileCount EQ 0>
        <div class="alert alert-info mb-0">You have no calendars or address books yet. Open webmail once (<code>/nc</code>) so your default calendar and address book are created, then continue with Step 4.</div>
<cfelse>
        <p>CalDAV Synchronizer syncs <strong>one calendar, task list or address book per profile</strong>. You need <strong>#profileCount# profile<cfif profileCount NEQ 1>s</cfif></strong>, one per line below. Skip the <strong>Tasks</strong> lines if you do not use Outlook tasks.</p>
        <table class="table table-sm mb-0">
          <thead><tr><th>Name</th><th>Kind</th><th>Outlook Folder to pick</th></tr></thead>
          <tbody>
          <cfloop array="#calendars#" index="c">
            <cfset badges = (c.shared ? ' <span class="badge text-bg-info">shared with you</span>' : '') & (c.readOnly ? ' <span class="badge text-bg-secondary">read only</span>' : '')>
            <!--- Nextcloud's own default calendar ("personal") and address
                 book ("contacts") go into Outlook's own folders, so new
                 appointments, accepted invites and reminders use the synced
                 folder. Everything else gets a new folder; names come from
                 outlook_cdsp_profiles.cfm and match the profiles file. --->
            <cfif c.events>
            <tr><td>#encodeForHTML(c.name)##badges#</td><td>Calendar</td><td>#folderCell("event|" & c.uri, "Calendar")#</td></tr>
            </cfif>
            <cfif c.tasks>
            <tr><td>#encodeForHTML(c.name)##badges#</td><td>Tasks</td><td>#folderCell("task|" & c.uri, "Tasks")#</td></tr>
            </cfif>
          </cfloop>
          <cfloop array="#addressbooks#" index="b">
            <tr><td>#encodeForHTML(b.name)#<cfif b.shared> <span class="badge text-bg-info">shared with you</span></cfif><cfif b.readOnly> <span class="badge text-bg-secondary">read only</span></cfif></td><td>Contacts</td><td>#folderCell("contact|" & b.uri, "Contacts")#</td></tr>
          </cfloop>
          </tbody>
        </table>
</cfif>
      </div>
    </div>

    <div class="card mb-3">
      <div class="card-header"><h3 class="card-title m-0">Step 4: Add the profiles</h3></div>
      <div class="card-body">
<cfif cdspXml NEQ "">
        <h5>Quickest: import them all at once</h5>
        <ol>
          <li><strong>Create the new folders first</strong>, named exactly as in Step 3 (skip this if Step 3 lists only the "(This computer only)" folders). In Outlook's folder list, right-click your account's <strong>Calendar</strong>, <strong>Contacts</strong> or <strong>Tasks</strong>, choose <strong>New Folder</strong>, and type the name.</li>
          <li><button type="button" class="btn btn-primary btn-sm" onclick="osDownloadProfiles()"><i class="fas fa-download"></i> Download profiles file</button> <small class="text-muted">(<code>hermes-outlook-profiles.cdsp</code>; it holds no password)</small></li>
          <li>In the <strong>Caldav Synchronizer</strong> ribbon, click <strong>Synchronization Profiles</strong>, then the <strong>Import profiles</strong> button, and choose the downloaded file.</li>
          <li>Click through the imported profiles (their names start with <strong>Hermes:</strong>). Each one should show its <strong>Outlook Folder</strong>. If one is empty, pick the folder Step 3 names for it. This happens when Outlook is not in English, because the folders are found by name.</li>
          <li>Click <strong>OK</strong>, then <strong>Synchronize now</strong>. If a profile reports <em>Unauthorized</em> or <em>Username or password was incorrect</em>, close and reopen Outlook, then <strong>Synchronize now</strong> again: the add-in reads the saved mail password when Outlook starts.</li>
        </ol>
        <p class="text-muted"><small>The profiles use the password Outlook saved for your email account (the app password above), so you do not type it again. If Calendar, Contacts or Tasks (This computer only) already hold items, back them up first: what the first sync does with items already there is not documented.</small></p>
        <h5>Or add each profile by hand</h5>
</cfif>
        <p>Each profile needs these settings:</p>
        <table class="table table-borderless table-sm align-middle mb-3" style="max-width: 760px;">
          <tbody>
            <tr>
              <th scope="row" class="text-nowrap" style="width: 9rem;"><label for="osDav">DAV URL</label></th>
              <td>
                <div class="input-group">
                  <input type="text" id="osDav" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(davBaseUrl)#">
                  <button type="button" class="btn btn-outline-secondary" onclick="osCopy('osDav', this)" title="Copy"><i class="fa fa-copy"></i></button>
                </div>
              </td>
            </tr>
            <tr>
              <th scope="row" class="text-nowrap"><label for="osUser">Username</label></th>
              <td>
                <div class="input-group">
                  <input type="text" id="osUser" class="form-control font-monospace" readonly value="#encodeForHTMLAttribute(session.email)#">
                  <button type="button" class="btn btn-outline-secondary" onclick="osCopy('osUser', this)" title="Copy"><i class="fa fa-copy"></i></button>
                </div>
              </td>
            </tr>
            <tr>
              <th scope="row" class="text-nowrap">Password</th>
              <td>the app password at the top of this page</td>
            </tr>
          </tbody>
        </table>
        <ol>
          <li>In the <strong>Caldav Synchronizer</strong> ribbon, click <strong>Synchronization Profiles</strong>, then <strong>Add new profile</strong>.</li>
          <li>Choose <strong>Nextcloud</strong> and click <strong>OK</strong>.</li>
          <li>Give the profile a name, for example the calendar's name.</li>
          <li>Paste the <strong>DAV URL</strong> and <strong>Username</strong> above, and the app password from the top of this page.</li>
          <li>Click <strong>Test or discover settings</strong> and pick the calendar, task list or address book for this profile.</li>
          <li>Under <strong>Outlook Folder</strong>, pick the folder Step 3 names for this line.
            <ul>
              <li><strong>Calendar (This computer only)</strong>, <strong>Contacts (This computer only)</strong>, <strong>Tasks (This computer only)</strong>: Outlook's own folders under your email account; Outlook adds "(This computer only)" to them for IMAP accounts. If they already hold items, back them up first: what the first sync does with items already there is not documented.</li>
              <li><strong>New ... folder</strong>: create it before you add the profile. In Outlook's folder list, right-click your account's <strong>Calendar</strong>, <strong>Contacts</strong> or <strong>Tasks</strong> and choose <strong>New Folder</strong>, and give it the name shown.</li>
            </ul>
          </li>
          <li>For a <strong>read only</strong> item, set the synchronization mode to <strong>Outlook &larr; Server (Merge)</strong>, so Outlook does not try to send changes back.</li>
          <li>Click <strong>OK</strong>. Repeat from the first step for the next line.</li>
        </ol>
        <p class="mb-0 text-muted"><small>Each profile syncs on its <strong>Synchronization interval (minutes)</strong>; <strong>Synchronize now</strong> in the Caldav Synchronizer ribbon syncs at once.</small></p>
      </div>
    </div>
  </div>
</div>
</cfoutput>

<script>
<cfif cdspXml NEQ "">
<cfoutput>var osProfilesText = "#encodeForJavaScript(cdspXml)#";</cfoutput>
</cfif>
function osDownloadProfiles() {
  if (typeof osProfilesText === 'undefined') { return; }
  var tz = 'Etc/GMT';
  try {
    var t = Intl.DateTimeFormat().resolvedOptions().timeZone;
    if (/^[A-Za-z_]+(\/[A-Za-z0-9_+\-]+){0,2}$/.test(t || '')) { tz = t; }
  } catch (e) {}
  var blob = new Blob([osProfilesText.split('HERMES_EVENT_TZ').join(tz)], {type: 'application/xml'});
  var a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'hermes-outlook-profiles.cdsp';
  // A blob: link looks like internal navigation to the html_head preloader,
  // which would then cover the page and never hide (no page load follows).
  a.className = 'no-preloader';
  document.body.appendChild(a);
  a.click();
  setTimeout(function() { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
}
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
