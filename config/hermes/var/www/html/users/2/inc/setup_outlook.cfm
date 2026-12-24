<!---
SETUP DEVICES - MICROSOFT OUTLOOK (WINDOWS) (#224 Phase 2b, guided in #417)

Outlook for Windows: built-in autodiscover for IMAP/SMTP, and the free
CalDAV Synchronizer add-in for Calendar/Contacts/Tasks against Nextcloud.

Three stages on url.client:
  ""        which Outlook? (the new Outlook cannot load the add-in)
  "new"     what works in the new Outlook, and how to go back to classic
  "classic" name the computer; the form posts generate_outlook_setup to
            inc/setup_outlook_action.cfm, which creates the app password,
            lists the user's calendars and address books, and continues on
            inc/setup_outlook_result.cfm (device=outlook-result).

Outlook for Mac is a separate card: it has no CalDAV/CardDAV, and CalDAV
Synchronizer is Windows-only.
--->

<cfparam name="url.client" default="">
<cfif NOT ListFind("classic,new", url.client)>
  <cfset url.client = "">
</cfif>

<cfoutput>
<div class="row mb-3">
  <div class="col-12">
    <a href="setup_devices.cfm<cfif url.client NEQ ''>?device=outlook</cfif>" class="btn btn-link p-0 mb-2"><i class="fas fa-arrow-left"></i> <cfif url.client EQ "">Pick a different device<cfelse>Back</cfif></a>
    <!--- #417: Outlook treats IMAP, CalDAV and CardDAV as second-class; say so
         before the user invests in the setup. Shown on every stage. --->
    <div class="alert alert-warning border-warning border-2 mb-3" role="alert">
      <h4 class="alert-heading"><i class="icon fas fa-exclamation-triangle"></i> Consider a different mail app</h4>
      <p>Outlook is built mainly for Microsoft's own services. Standard email (IMAP), calendars and contacts are second-class in it: email has to be set up by hand to keep it out of the Microsoft cloud, and calendars and contacts need a separate add-in with one profile for each calendar and address book.</p>
      <p class="mb-0"><a href="setup_devices.cfm?device=thunderbird" class="alert-link">Thunderbird</a> is free and sets up email, calendar and contacts by itself from your email address. If you want to use Outlook anyway, follow the steps below.</p>
    </div>
    <div class="card">
      <div class="card-header">
        <h3 class="card-title m-0"><i class="fab fa-windows"></i> Microsoft Outlook (Windows)</h3>
      </div>

<cfif url.client EQ "">
      <div class="card-body">
        <cfinclude template="setup_outlook_cloud_warning.cfm">
        <p>Outlook gets your email by itself. For your calendar, contacts and tasks it needs the free <strong>CalDAV Synchronizer</strong> add-in, and add-ins only run in <strong>classic</strong> Outlook.</p>
        <h5>Which Outlook do you have?</h5>
        <ul>
          <li>Open the Windows <strong>Start</strong> menu and search for <em>Outlook</em>. Classic Outlook is listed as <strong>Outlook (classic)</strong>; the new one is just <strong>Outlook</strong>.</li>
          <li>In the new Outlook a <strong>New Outlook</strong> switch shows at the top right of the window.</li>
        </ul>
        <a href="setup_devices.cfm?device=outlook&client=classic" class="btn btn-primary me-2 mb-2">Classic Outlook</a>
        <a href="setup_devices.cfm?device=outlook&client=new" class="btn btn-outline-secondary mb-2">New Outlook</a>
      </div>

<cfelseif url.client EQ "new">
      <div class="card-body">
        <cfinclude template="setup_outlook_cloud_warning.cfm">
        <div class="alert alert-warning">
          <h5 class="mb-1"><i class="icon fas fa-exclamation-triangle"></i> The new Outlook cannot sync your calendar and contacts</h5>
          <p class="mb-0">It does not run add-ins such as CalDAV Synchronizer.</p>
        </div>
        <h5>Option 1: switch to classic Outlook (recommended)</h5>
        <ol>
          <li>In the new Outlook, use the <strong>New Outlook</strong> switch at the top right and choose <strong>Switch back to classic Outlook</strong>, or go to <strong>Help</strong> &rarr; <strong>Go to classic Outlook</strong>.</li>
          <li>If neither is there, classic Outlook is not installed on this computer. It comes with Microsoft 365 desktop apps; ask whoever looks after your computer.</li>
          <li>Then <a href="setup_devices.cfm?device=outlook&client=classic">set up classic Outlook</a>.</li>
        </ol>
        <h5>Option 2: use another mail app, or webmail</h5>
        <p class="mb-2">Use <a href="setup_devices.cfm?device=thunderbird">Thunderbird</a>, which sets up email, calendar and contacts by itself, or use everything in the browser in webmail at <code>/nc</code>.</p>
        <p class="mb-0">Do not add this account to the new Outlook: it always syncs IMAP accounts through the Microsoft cloud (see the warning above).</p>
      </div>

<cfelse>
      <div class="card-body">
        <cfinclude template="setup_outlook_cloud_warning.cfm">
        <p>This sets up <strong>email, calendar, contacts and tasks</strong> in classic Outlook. You will get:</p>
        <ul>
          <li>an app password made for this computer (one password for everything; revoke it any time in <a href="view_app_passwords.cfm">My App Passwords</a>),</li>
          <li>step-by-step manual setup with the settings to paste (copy buttons), so Outlook connects straight to this server,</li>
          <li>the list of your calendars and address books, so you know how many to add in CalDAV Synchronizer.</li>
        </ul>
      </div>
      <div class="card-footer">
        <form method="post" action="setup_devices.cfm?device=outlook&client=classic">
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
</cfif>

    </div>
  </div>
</div>
</cfoutput>
