<!---
SETUP DEVICES - MICROSOFT OUTLOOK (MAC) (#224 Phase 2b; guided like the
Windows page in v261214)

Outlook for Mac is split out from Outlook for Windows because:
  1. Outlook for Mac has NO native CalDAV / CardDAV support, and CalDAV
     Synchronizer is Windows-only, so calendar and contacts go into the
     macOS Calendar and Contacts apps pointed at Nextcloud DAV.
  2. Outlook for Mac does NOT fill in IMAP / SMTP servers for this server:
     Add Account -> email -> Choose the provider: IMAP -> "Sync directly
     with IMAP" (the other choice syncs through the Microsoft cloud) ->
     manual server page. Verified on a Mac 2026-12-25.

Same shape as inc/setup_outlook.cfm: warnings, then name the computer; the
form posts generate_outlook_setup with platform=mac to
inc/setup_outlook_action.cfm, which creates the app password and continues on
inc/setup_outlook_mac_result.cfm (device=outlook-mac-result).
--->

<cfoutput>
<div class="row mb-3">
  <div class="col-12">
    <a href="setup_devices.cfm" class="btn btn-link p-0 mb-2"><i class="fas fa-arrow-left"></i> Pick a different device</a>
    <div class="alert alert-warning border-warning border-2 mb-3" role="alert">
      <h4 class="alert-heading"><i class="icon fas fa-exclamation-triangle"></i> Consider a different mail app</h4>
      <p>Outlook is built mainly for Microsoft's own services. Standard email (IMAP) is second-class in it: it has to be set up by hand to keep it out of the Microsoft cloud. On a Mac, Outlook does not do calendars and contacts for this server at all.</p>
      <p class="mb-2">On a Mac you have two solid options that set up email, calendar and contacts together:</p>
      <ul class="mb-2">
        <li><a href="setup_devices.cfm?device=apple" class="alert-link">iPhone, iPad, or Mac (Apple apps)</a>: one downloadable profile sets up Apple Mail, Calendar and Contacts at once.</li>
        <li><a href="setup_devices.cfm?device=thunderbird" class="alert-link">Thunderbird</a>: free, and sets up all three by itself from your email address.</li>
      </ul>
      <p class="mb-0">If you want to use Outlook anyway, follow the steps below.</p>
    </div>
    <div class="card">
      <div class="card-header">
        <h3 class="card-title m-0"><i class="fab fa-apple"></i> Microsoft Outlook (Mac)</h3>
      </div>
      <div class="card-body">
        <div class="alert alert-info mb-3">
          <h6 class="mb-1"><i class="icon fas fa-info-circle"></i> Outlook for Mac does not support calendars and contacts</h6>
          <p class="mb-0">Microsoft has never implemented CalDAV/CardDAV in Outlook for Mac, and the Windows-only CalDAV Synchronizer add-in does not run on macOS. This page sets up email in Outlook, and your calendar and contacts in the Mac's own Calendar and Contacts apps.</p>
        </div>
        <cfinclude template="setup_outlook_mac_cloud_warning.cfm">
        <p>This sets up <strong>email in Outlook</strong>, and <strong>calendar and contacts</strong> in the Mac's Calendar and Contacts apps. You will get:</p>
        <ul>
          <li>an app password made for this Mac (one password for everything; revoke it any time in <a href="view_app_passwords.cfm">My App Passwords</a>),</li>
          <li>step-by-step manual setup with the settings to paste (copy buttons), so Outlook connects straight to this server,</li>
          <li>the address and user name to paste into Calendar and Contacts.</li>
        </ul>
      </div>
      <div class="card-footer">
        <form method="post" action="setup_devices.cfm?device=outlook-mac">
          <input type="hidden" name="action" value="generate_outlook_setup">
          <input type="hidden" name="platform" value="mac">
          <div class="row">
            <div class="col-md-6 mb-3">
              <label class="form-label" for="outlookMacLabel"><strong>Computer name</strong> <span class="text-danger">*</span></label>
              <input type="text" class="form-control" id="outlookMacLabel" name="label" value="Outlook on Mac" maxlength="100" required pattern="[A-Za-z0-9 ._()@+\-]{1,100}" autocomplete="off">
              <small class="text-muted">Shown in My App Passwords so you can recognize and revoke it later. Letters, digits, spaces and <code>. _ ( ) @ + -</code>.</small>
            </div>
          </div>
          <button type="submit" class="btn btn-primary"><i class="fas fa-key"></i> Create app password and continue</button>
          <a href="setup_devices.cfm" class="btn btn-link">Cancel</a>
        </form>
      </div>
    </div>
  </div>
</div>
</cfoutput>
