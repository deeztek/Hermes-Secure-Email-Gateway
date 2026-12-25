<!---
SETUP DEVICES - MICROSOFT OUTLOOK (WINDOWS) (#224 Phase 2b, guided in #417)

Outlook for Windows: built-in autodiscover for IMAP/SMTP, and the free
CalDAV Synchronizer add-in for Calendar/Contacts/Tasks against Nextcloud.

One page, classic Outlook only: a warning at the top says how to tell the
two Outlook apps apart (the new Outlook runs no add-ins and syncs IMAP through
the Microsoft cloud). The user names the computer; the form posts
generate_outlook_setup to inc/setup_outlook_action.cfm, which creates the app
password, lists the user's calendars and address books, and continues on
inc/setup_outlook_result.cfm (device=outlook-result). Old links with
url.client (classic/new, from the earlier which-Outlook chooser) land here too.

Outlook for Mac is a separate card: it has no CalDAV/CardDAV, and CalDAV
Synchronizer is Windows-only.
--->

<cfoutput>
<div class="row mb-3">
  <div class="col-12">
    <a href="setup_devices.cfm" class="btn btn-link p-0 mb-2"><i class="fas fa-arrow-left"></i> Pick a different device</a>
    <!--- #417: Outlook treats IMAP, CalDAV and CardDAV as second-class; say so
         before the user invests in the setup. --->
    <div class="alert alert-warning border-warning border-2 mb-3" role="alert">
      <h4 class="alert-heading"><i class="icon fas fa-exclamation-triangle"></i> Consider a different mail app</h4>
      <p>Outlook is built mainly for Microsoft's own services. Standard email (IMAP), calendars and contacts are second-class in it: email has to be set up by hand to keep it out of the Microsoft cloud, and calendars and contacts need a separate add-in with one profile for each calendar and address book.</p>
      <p class="mb-0"><a href="setup_devices.cfm?device=thunderbird" class="alert-link">Thunderbird</a> is free and sets up email, calendar and contacts by itself from your email address. If you want to use Outlook anyway, follow the steps below.</p>
    </div>
    <div class="card">
      <div class="card-header">
        <h3 class="card-title m-0"><i class="fab fa-windows"></i> Microsoft Outlook (Windows)</h3>
      </div>

      <div class="card-body">
        <div class="alert alert-danger border-danger border-2" role="alert">
          <h4 class="alert-heading"><i class="icon fas fa-exclamation-triangle"></i> Only Outlook (classic) is supported</h4>
          <p>Windows has two different Outlook apps, each with its own icon. Use <strong>Outlook (classic)</strong>:</p>
          <ul>
            <li>Open the Windows <strong>Start</strong> menu, search for <em>Outlook</em> and open <strong>Outlook (classic)</strong>. The app called just <strong>Outlook</strong> is the new Outlook (on older Office versions, classic Outlook may also show as just <strong>Outlook</strong>).</li>
            <li>If the window has a <strong>New Outlook</strong> switch at the top right, it is the new Outlook. Do not add this account there: it runs no add-ins, so your calendar and contacts cannot sync, and it syncs your email through the Microsoft cloud.</li>
            <li>No Outlook (classic) on this computer? It comes with the Microsoft 365 desktop apps; ask whoever looks after your computer. Otherwise use <a href="setup_devices.cfm?device=thunderbird" class="alert-link">Thunderbird</a>, or webmail in the browser at <code>/nc</code>.</li>
          </ul>
        </div>
        <cfinclude template="setup_outlook_cloud_warning.cfm">
        <p>This sets up <strong>email, calendar, contacts and tasks</strong> in classic Outlook. You will get:</p>
        <ul>
          <li>an app password made for this computer (one password for everything; revoke it any time in <a href="view_app_passwords.cfm">My App Passwords</a>),</li>
          <li>step-by-step manual setup with the settings to paste (copy buttons), so Outlook connects straight to this server,</li>
          <li>the list of your calendars and address books, so you know how many to add in CalDAV Synchronizer.</li>
        </ul>
      </div>
      <div class="card-footer">
        <form method="post" action="setup_devices.cfm?device=outlook">
          <input type="hidden" name="action" value="generate_outlook_setup">
          <div class="row">
            <div class="col-md-6 mb-3">
              <label class="form-label" for="outlookLabel"><strong>Computer name</strong> <span class="text-danger">*</span></label>
              <input type="text" class="form-control" id="outlookLabel" name="label" value="Outlook on work PC" maxlength="100" required pattern="[A-Za-z0-9 ._()@+\-]{1,100}" autocomplete="off">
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
