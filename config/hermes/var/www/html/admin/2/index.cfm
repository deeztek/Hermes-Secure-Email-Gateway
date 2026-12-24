<!DOCTYPE html>

 <!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Pro Edition.

Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.

You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
  --->

<html lang="en">



<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes SEG | Welcome</title>

  <cfinclude template="./inc/html_head.cfm" />

</head>
<body class="layout-fixed sidebar-expand-lg bg-body-tertiary">
<div class="app-wrapper">



  <cfinclude template="./inc/top_navbar.cfm" />
  <cfinclude template="./inc/main_sidebar.cfm" />

  <!-- Content Wrapper. Contains page content -->
  <main class="app-main">
    <!-- Content Header (Page header) -->
    <div class="content-header">
      <div class="container-fluid">
        <div class="row mb-2">
          <div class="col-sm-6">
            <cfoutput>
            <h1 class="m-0">Welcome #session.theUser#!</h1>
            <!---
            <h2 class="m-0">Group Member: #session.thegroups#</h2>
            --->
            <cfif StructKeyExists(session, "previous_login") AND IsDate(session.previous_login)>
              <small class="text-muted"><i class="fas fa-clock me-1"></i>Last login: #DateTimeFormat(session.previous_login, "yyyy/mm/dd HH:nn")#</small>
            <cfelseif StructKeyExists(session, "previous_login")>
              <small class="text-muted"><i class="fas fa-clock me-1"></i>Last login: First login</small>
            </cfif>
          </cfoutput>

          </div><!-- /.col -->
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="#">Home</a></li>
              <li class="breadcrumb-item active">Home</li>
            </ol>
          </div><!-- /.col -->
        </div><!-- /.row -->
      </div><!-- /.container-fluid -->
    </div>
    <!-- /.content-header -->

    <!-- Main content -->
    <div class="content">
      <div class="container-fluid">

        <!---
        <div class="alert alert-warning alert-dismissible">
          <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true">&times;</button>
             
          <p><i class="icon fas fa-exclamation-triangle"></i>Welcome to new Hermes SEG 2.0 Web GUI. The new Web GUI is still a work in progress. Some of the navigation links will take you to the old Web GUI. We appreciate your patience as we continue to improve Hermes SEG.</p>

          <!--- /DIV class="alert alert-warning alert-dismissible" --->
          </div>
        --->
      
<!--- Database credential injection into config files is now handled by
     /opt/hermes/scripts/rotate_db_credentials.sh which is called by the
     install script after container startup. The wizard_settings flag and
     the CFML credential updaters (update_postfix_config_files.cfm,
     update_djigzo_config_files.cfm, update_syslog_config_files.cfm)
     have been retired in favor of the bash script approach, which can
     also handle ALTER USER and full service restarts without depending
     on a working datasource connection. --->



  <!--- CHECK IF HERMES.KEY EXISTS AND IS NON-BLANK; GENERATE IF NEITHER ---><!--- Self-healing: on fresh installs (or if the file ever gets deleted) the
       file may not exist yet. Create an empty placeholder so the read below
       succeeds; the existing if-blank guard then calls generate_hermes_key.cfm
       which populates it with a fresh AES-256 key. This keeps the install
       script out of the hermes-key business entirely. --->
<cfif NOT FileExists("/opt/hermes/keys/hermes.key")>
  <cffile action="write" file="/opt/hermes/keys/hermes.key" output="" addnewline="no" mode="600">
</cfif>
<cffile action="read" file="/opt/hermes/keys/hermes.key" variable="authkey">

<cfif #authkey# is "">

<!--- GENERATE HERMES KEY --->
<cfinclude template="./inc/generate_hermes_key.cfm">

<!--- #authkey# is "" --->
</cfif>

<!--- GENERATE CIPHERMAIL SERVER, CLIENT AND MAIL KEYWORDS IF EMPTY --->
<cfquery name="get_serverkeyword" datasource="hermes">
  select property, value from encryption_settings where property='user.serverSecret'
  </cfquery>

<cfif #get_serverkeyword.value# is "">

<!--- GENERATE SERVER KEYWORD --->
<cfinclude template="./inc/generate_ciphermail_server_secret.cfm">

<!--- /CFIF #get_serverkeyword.value# is "" --->
</cfif>

 <cfquery name="get_clientkeyword" datasource="hermes">
  select property, value from encryption_settings where property='user.clientSecret'
  </cfquery>

<cfif #get_clientkeyword.value# is "">

<!--- GENERATE CLIENT KEYWORD --->
<cfinclude template="./inc/generate_ciphermail_client_secret.cfm">

<!--- /CFIF #get_clientkeyword.value# is "" --->
</cfif>

<cfquery name="get_mailkeyword" datasource="hermes">
select property, value from encryption_settings where property='user.systemMailSecret'
</cfquery>
  
<cfif #get_mailkeyword.value# is "">

  <!--- GENERATE MAIL KEYWORD --->
<cfinclude template="./inc/generate_ciphermail_mail_secret.cfm">

<!--- /CFIF #get_mailkeyword.value# --->
</cfif>


<!--- GET SYSTEM RESOURCES AND INFO --->


<cfinclude template="./inc/get_system_uptime.cfm" />
<cfinclude template="./inc/get_system_version_build.cfm" />
<cfinclude template="./inc/get_system_reboot_required.cfm" />
<cfinclude template="./inc/check_system_update.cfm" />

<!--- Generate container IPs file for fail2ban API notify script --->
<!--- This file is read by hermes-api-notify.sh which can't use Docker DNS in host network mode --->
<cfinclude template="./inc/generate_container_ips.cfm" />



<div id="systemresources">

  <cfinclude template="./inc/get_system_resources.cfm" />

<!--- /DIV id=systemresources --->
</div>

 <!-- System Info Card -->
 <div class="card mb-4">
  <div class="card-header">
    <h3 class="card-title">
      <i class="fas fa-info"></i>
     System Info
    </h3>


  <!-- /.card-header -->
</div>



  <div class="card-body table-responsive">

    <div class="row">

      <table class="table">
        <thead>
        <tr>
          <th>Version</th>
          <th>Build</th>
          <th>Edition</th>
          <th>Uptime</th>
          <th>Console IP or FQDN</th>
          <th>License Status</th>
          <th>OS Updates</th>
          <th>Hermes Update</th>
     
    
        </tr>
        </thead>
        <tbody>

          <tr>
            <cfoutput>
            <td>#theVersion#</td>
            <td>#theBuild#</td>

            <cfif session.license EQ "TAMPERED">
            <td>Pro <span class="text-danger">(Templates Modified)</span></td>
            <cfelseif session.license EQ "PENDING_VALIDATION">
            <td>Pro <span class="text-warning">(Validation Required)</span></td>
            <cfelseif #session.edition# is "Community">
            <td>#session.edition#&nbsp;&nbsp;<a href='view_system_settings.cfm'>ENTER SERIAL</a></td>
            <cfelseif #session.edition# is "Pro">
              <td>#session.edition#</td>
            <cfelse>
              <td>N/A</td>
          </cfif>

            <td>#uptime# Days</td>
            <td>#ConsoleHost#</td>


<cfif session.license EQ "TAMPERED">
  <td class="text-danger">Template integrity violation</td>
<cfelseif session.license EQ "PENDING_VALIDATION">
  <td class="text-warning">Online validation required</td>
<cfelseif #session.edition# is "Pro">
  <cfif #session.license# is "VALID">
    <td>#session.license# EXPIRES #session.licenseexpires#</td>
  <cfelseif #session.license# is "EXPIRED">
    <td>#session.license# ON #session.licenseexpires#</td>
  <cfelseif #session.license# is "VIOLATION">
    <td>VIOLATION</td>
  <cfelseif #session.license# is "N/A">
    <td>N/A</td>
  <!--- /CFIF #session.license# --->
  </cfif>
<cfelseif #session.edition# is "Community">
  <td>N/A</td>
 <!--- /CFIF #session.edition# --->
</cfif>         



          <cfif #mustreboot# is "2">
            <td>REBOOT REQUIRED</td>
          <cfelse>
            <td>NO REBOOT REQUIRED</td>
          </cfif>

<cfif #hermesupdate# contains 'UPDATEFOUND'>

  <td>
  <a href="##" data-bs-toggle="modal" data-bs-target="##releaseNotesModal" data-build="#build#" class="release-notes-link">UPDATE BUILD #build# FOUND</a>
</td>

<cfelseif IsDefined("hermesupdatestale") AND hermesupdatestale EQ 1>

  <!--- Unverified reading (issue 288). PENDING / UNAVAILABLE used to render as
       plain text identical in weight to a healthy "LATEST VERSION", so a
       scheduler that had stopped feeding this cell looked like a normal
       state and went unnoticed indefinitely. Flag it, say why, and offer
       the one-click check so it is resolvable from here. --->
  <td>
    <span class="text-warning" title="#EncodeForHTMLAttribute(hermesupdatehint)#">
      <i class="fas fa-exclamation-triangle"></i> #hermesupdate#
    </span>
    <br>
    <a href="inc/run_update_check.cfm" class="small">Check now</a>
  </td>

<cfelse>

  <td>#hermesupdate#</td>

</cfif>

         

          </cfoutput>
         
      </tr>
            
                  
                  </tbody>
                </table>


<!--- /DIV class="row" --->
</div>

      
    <!--- /DIV class="card-body table-responsive" --->
    </div>

        <!--- /DIV class="card" --->
      </div>

<!-- Message Statistics Card -->
<div class="card mb-4">
  <div class="card-header d-flex justify-content-between align-items-center">
    <h3 class="card-title">
      <i class="fas fa-envelope"></i>
      Messages Processed
    </h3>
    <div class="card-tools d-flex gap-2 align-items-center">
      <!--- #437: the chart by message type (default) or by direction. --->
      <div class="btn-group btn-group-sm" role="group" aria-label="Chart view">
        <input type="radio" class="btn-check" name="messageView" id="messageViewType" value="type" checked>
        <label class="btn btn-outline-secondary" for="messageViewType">By type</label>
        <input type="radio" class="btn-check" name="messageView" id="messageViewDirection" value="direction">
        <label class="btn btn-outline-secondary" for="messageViewDirection">By direction</label>
      </div>
      <select id="messagePeriodSelect" class="form-select form-select-sm" style="width: auto;">
        <option value="0.25">Past 15 Minutes</option>
        <option value="1">Past Hour</option>
        <option value="8">Past 8 Hours</option>
        <option value="12">Past 12 Hours</option>
        <option value="24" selected>Past 24 Hours</option>
        <option value="168">Past 7 Days</option>
        <option value="336">Past 14 Days</option>
        <option value="504">Past 21 Days</option>
        <option value="720">Past 30 Days</option>
      </select>
    </div>
  </div>

  <div class="card-body">
    <div class="row">
      <div class="col-md-8">
        <div class="chart-container" style="position: relative; height: 250px;">
          <canvas id="messageStatsChart"></canvas>
        </div>
      </div>
      <div class="col-md-4">
        <div class="d-flex flex-column justify-content-center h-100">
          <h4 class="text-center mb-3">Total: <span id="stat-total" class="fw-bold">0</span></h4>
          <table class="table table-sm table-borderless">
            <tbody>
              <tr>
                <td><span class="badge" style="background-color: #28a745;">&nbsp;&nbsp;</span> Clean</td>
                <td class="text-end fw-bold" id="stat-clean">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #ffc107;">&nbsp;&nbsp;</span> Spam</td>
                <td class="text-end fw-bold" id="stat-spam">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #dc3545;">&nbsp;&nbsp;</span> Virus</td>
                <td class="text-end fw-bold" id="stat-virus">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #6c757d;">&nbsp;&nbsp;</span> Banned</td>
                <td class="text-end fw-bold" id="stat-banned">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #343a40;">&nbsp;&nbsp;</span> Bad Header</td>
                <td class="text-end fw-bold" id="stat-badheader">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #17a2b8;">&nbsp;&nbsp;</span> Other</td>
                <td class="text-end fw-bold" id="stat-other">0</td>
              </tr>
              <tr class="border-top">
                <td><span class="badge" style="background-color: #0d6efd;">&nbsp;&nbsp;</span> Inbound <small class="text-muted">(from outside)</small></td>
                <td class="text-end fw-bold" id="stat-inbound">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #6f42c1;">&nbsp;&nbsp;</span> Outbound <small class="text-muted">(sent by your users)</small></td>
                <td class="text-end fw-bold" id="stat-outbound">0</td>
              </tr>
            </tbody>
          </table>
          <small id="stat-limit-note" class="text-muted" style="display: none;">
            <i class="fas fa-info-circle"></i> Showing most recent 10,000 messages
          </small>
        </div>
      </div>
    </div>
  </div>
  <!--- /DIV class="card" --->
</div>

<!--- Top Spam (#438) and Certificates (#439). Both load from their API
     after the page renders. --->
<div class="row">
  <div class="col-lg-8">
    <div class="card mb-4">
      <div class="card-header d-flex justify-content-between align-items-center">
        <h3 class="card-title"><i class="fas fa-ban"></i> Top Spam</h3>
        <div class="card-tools d-flex gap-2 align-items-center">
          <a id="topSpamHistoryLink" href="view_message_history.cfm" class="btn btn-sm btn-outline-secondary" title="Open this period's spam in Message History">Message History</a>
          <select id="topSpamPeriodSelect" class="form-select form-select-sm" style="width: auto;" aria-label="Top Spam period">
            <option value="1">Last hour</option>
            <option value="24" selected>Last 24 hours</option>
            <option value="168">Last 7 days</option>
            <option value="720">Last 30 days</option>
          </select>
        </div>
      </div>
      <div class="card-body">
        <div class="row">
          <div class="col-md-6">
            <h6 class="text-muted">Senders</h6>
            <table class="table table-sm mb-0">
              <thead><tr><th>Address</th><th class="text-end">Spam</th></tr></thead>
              <tbody id="topSpamSenders"><tr><td colspan="2" class="text-muted">Loading...</td></tr></tbody>
            </table>
          </div>
          <div class="col-md-6">
            <h6 class="text-muted">Recipients</h6>
            <table class="table table-sm mb-0">
              <thead><tr><th>Address</th><th class="text-end">Spam</th></tr></thead>
              <tbody id="topSpamRecipients"><tr><td colspan="2" class="text-muted">Loading...</td></tr></tbody>
            </table>
          </div>
        </div>
        <small class="text-muted d-block mt-2"><span class="badge text-bg-danger">Sent from inside</span> marks spam sent through this server by your own users or networks. That usually means a compromised account or device.</small>
      </div>
    </div>
  </div>
  <div class="col-lg-4">
    <div class="card mb-4">
      <div class="card-header d-flex justify-content-between align-items-center">
        <h3 class="card-title"><i class="fas fa-certificate"></i> Certificates</h3>
        <div class="card-tools">
          <a href="view_system_certificates.cfm" class="btn btn-sm btn-outline-secondary">System Certificates</a>
        </div>
      </div>
      <div class="card-body">
        <table class="table table-sm mb-0">
          <thead><tr><th>Certificate</th><th class="text-end">Expires</th></tr></thead>
          <tbody id="certExpiryRows"><tr><td colspan="2" class="text-muted">Loading...</td></tr></tbody>
        </table>
        <small class="text-muted d-block mt-2">Acme certificates renew on their own about 30 days before they expire. Imported certificates must be replaced by hand.</small>
      </div>
    </div>
  </div>
</div>

<!--- Link Guard / Intrusion Prevention activity (Pro; one line on Community) --->
<cfinclude template="./inc/dashboard_pro_activity.cfm">

        <!-- System Resources Card -->
        <div class="card mb-4">

          <div class="card-header">
            <h3 class="card-title">
              <i class="fas fa-chart-bar"></i>
             System Resources
            </h3>


       <!-- /.card-header -->
</div>



          <div class="card-body" id="systemresources">

            <div class="row g-4">
              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-cpu" data-value="#cpu#" data-color="###cpucolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#cpu#</div>
                </div>
                </cfoutput>
                <div class="knob-label">CPU Utilization %</div>
              </div>
              <!-- ./col -->

              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-mem" data-value="#mem#" data-color="###memcolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#mem#</div>
                </div>
                </cfoutput>
                <div class="knob-label">Memory Utilization %</div>
              </div>
              <!-- ./col -->

              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-root" data-value="#rootusage#" data-color="###rootusagecolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#rootusage#</div>
                </div>
                </cfoutput>
                <div class="knob-label">Root FileSystem Utilization %</div>
              </div>
              <!-- ./col -->


              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-data" data-value="#datausage#" data-color="###datausagecolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#datausage#</div>
                </div>
                </cfoutput>
                <div class="knob-label">Data FileSystem Utilization %</div>
              </div>
              <!-- ./col -->

              <!--- Archive tier ring -- #260 (Amavis quarantine on its own tier) --->
              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-archive" data-value="#archiveusage#" data-color="###archiveusagecolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#archiveusage#</div>
                </div>
                </cfoutput>
                <div class="knob-label">Archive FileSystem Utilization %</div>
              </div>
              <!-- ./col -->

              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-vmail" data-value="#vmailusage#" data-color="###vmailusagecolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#vmailusage#</div>
                </div>
                </cfoutput>
                <div class="knob-label">Vmail FileSystem Utilization %</div>
              </div>
              <!-- ./col -->

              <div class="col-6 col-md text-center">
                <cfoutput>
                <div class="progress-ring-container" id="ring-nextcloud" data-value="#nextcloudusage#" data-color="###nextcloudusagecolor#">
                  <svg class="progress-ring" width="90" height="90">
                    <circle class="progress-ring-bg" cx="45" cy="45" r="38" />
                    <circle class="progress-ring-circle" cx="45" cy="45" r="38" />
                  </svg>
                  <div class="progress-ring-text">#nextcloudusage#</div>
                </div>
                </cfoutput>
                <div class="knob-label">Nextcloud FileSystem Utilization %</div>
              </div>
              <!-- ./col -->

  <!--- /DIV class="row" --->
</div>

      
<!--- /DIV class="card-body table-responsive" --->
</div>

    <!--- /DIV class="card" --->
  </div>
                      

</div><!-- /.col -->
</div><!-- /.row -->
           
           
      
      <!-- /.container-fluid -->
    </div>
    <!-- /.content -->
  </div>
  </main><!-- replaced content-wrapper -->


  <cfinclude template="./inc/main_footer.cfm" />

<!-- Release Notes Modal -->
<div class="modal fade" id="releaseNotesModal" tabindex="-1" aria-labelledby="releaseNotesModalLabel" aria-hidden="true">
  <div class="modal-dialog modal-lg modal-dialog-scrollable">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title" id="releaseNotesModalLabel">Release Notes</h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
      </div>
      <div class="modal-body" id="releaseNotesContent">
        <div class="text-center">
          <div class="spinner-border" role="status">
            <span class="visually-hidden">Loading...</span>
          </div>
          <p>Loading release notes...</p>
        </div>
      </div>
      <div class="modal-footer">
        <a href="#" id="githubReleaseLink" target="_blank" class="btn btn-primary">View on GitHub</a>
        <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Close</button>
      </div>
    </div>
  </div>
</div>

<!-- Release Notes Modal Script (Vanilla JS) -->
<script>
document.addEventListener('DOMContentLoaded', function() {
  // Handle release notes link click
  document.querySelectorAll('.release-notes-link').forEach(function(link) {
    link.addEventListener('click', function(e) {
      var buildNumber = this.getAttribute('data-build');
      // Tag format is vYYMMDD (e.g. v260119) -- the GitHub release tag is
      // the build number itself, no `build-` prefix. Pre-#218 code added
      // a `build-` prefix that doesn't match the canonical tag scheme.
      var githubReleaseUrl = 'https://github.com/deeztek/Hermes-Secure-Email-Gateway/releases/tag/' + buildNumber;
      var githubApiUrl = 'https://api.github.com/repos/deeztek/Hermes-Secure-Email-Gateway/releases/tags/' + buildNumber;

      // Update modal title and GitHub link
      document.getElementById('releaseNotesModalLabel').textContent = 'Release Notes - Build ' + buildNumber;
      document.getElementById('githubReleaseLink').href = githubReleaseUrl;

      // Show loading state
      document.getElementById('releaseNotesContent').innerHTML =
        '<div class="text-center">' +
          '<div class="spinner-border" role="status">' +
            '<span class="visually-hidden">Loading...</span>' +
          '</div>' +
          '<p>Loading release notes...</p>' +
        '</div>';

      // Fetch release notes from GitHub API
      fetch(githubApiUrl)
        .then(function(response) {
          if (!response.ok) throw new Error('HTTP ' + response.status);
          return response.json();
        })
        .then(function(data) {
          if (data && data.body) {
            var releaseNotes = convertMarkdownToHtml(data.body);
            document.getElementById('releaseNotesContent').innerHTML =
              '<h6>Published: ' + new Date(data.published_at).toLocaleDateString() + '</h6>' +
              '<hr>' +
              '<div class="release-notes-body">' + releaseNotes + '</div>';
          } else {
            document.getElementById('releaseNotesContent').innerHTML =
              '<div class="alert alert-warning">' +
                '<i class="fas fa-exclamation-triangle"></i> No release notes found for this build.' +
              '</div>';
          }
        })
        .catch(function(error) {
          document.getElementById('releaseNotesContent').innerHTML =
            '<div class="alert alert-danger">' +
              '<i class="fas fa-times-circle"></i> Error loading release notes: ' + error.message + '<br>' +
              '<small>The release may not exist yet or GitHub API rate limit exceeded.</small>' +
            '</div>' +
            '<p>You can view the release directly on GitHub:</p>' +
            '<a href="' + githubReleaseUrl + '" target="_blank" class="btn btn-outline-primary">' +
              '<i class="fab fa-github"></i> View Release on GitHub' +
            '</a>';
        });
    });
  });

  // Basic Markdown to HTML converter
  function convertMarkdownToHtml(markdown) {
    if (!markdown) return '';

    var html = markdown
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/^### (.*$)/gim, '<h5>$1</h5>')
      .replace(/^## (.*$)/gim, '<h4>$1</h4>')
      .replace(/^# (.*$)/gim, '<h3>$1</h3>')
      .replace(/\*\*(.*?)\*\*/g, '<strong>$1</strong>')
      .replace(/\*(.*?)\*/g, '<em>$1</em>')
      .replace(/```([\s\S]*?)```/g, '<pre><code>$1</code></pre>')
      .replace(/`(.*?)`/g, '<code>$1</code>')
      .replace(/^\s*[-*]\s+(.*$)/gim, '<li>$1</li>')
      .replace(/\[(.*?)\]\((.*?)\)/g, '<a href="$2" target="_blank">$1</a>')
      .replace(/\n\n/g, '</p><p>')
      .replace(/\n/g, '<br>');

    html = html.replace(/(<li>.*<\/li>)/s, '<ul>$1</ul>');
    html = '<p>' + html + '</p>';

    return html;
  }
});
</script>

<!-- System Resources - CSS Progress Rings (Vanilla JS) -->
<script>
(function() {
  var RING_RADIUS = 38;
  var RING_CIRCUMFERENCE = 2 * Math.PI * RING_RADIUS;

  // Function to update a progress ring
  function updateProgressRing(id, value, color) {
    var container = document.getElementById(id);
    if (!container) return;

    // Default to 0 if value is undefined, null, or not a number
    var numValue = (value !== undefined && value !== null && !isNaN(value)) ? Number(value) : 0;

    var circle = container.querySelector('.progress-ring-circle');
    var text = container.querySelector('.progress-ring-text');

    if (circle && text) {
      // Calculate stroke offset (0 = full, circumference = empty)
      var offset = RING_CIRCUMFERENCE - (numValue / 100) * RING_CIRCUMFERENCE;
      circle.style.strokeDasharray = RING_CIRCUMFERENCE + ' ' + RING_CIRCUMFERENCE;
      circle.style.strokeDashoffset = offset;
      circle.style.stroke = color || '#20c997';
      text.textContent = numValue;
    }
  }

  // Initialize all progress rings on page load
  function initProgressRings() {
    document.querySelectorAll('.progress-ring-container').forEach(function(container) {
      var value = parseInt(container.getAttribute('data-value')) || 0;
      var color = container.getAttribute('data-color') || '#20c997';
      var circle = container.querySelector('.progress-ring-circle');

      if (circle) {
        circle.style.strokeDasharray = RING_CIRCUMFERENCE + ' ' + RING_CIRCUMFERENCE;
        var offset = RING_CIRCUMFERENCE - (value / 100) * RING_CIRCUMFERENCE;
        circle.style.strokeDashoffset = offset;
        circle.style.stroke = color;
      }
    });
  }

  // Function to fetch and update system resources
  function refreshSystemResources() {
    fetch('/admin/2/api/get_system_resources.cfm?_=' + Date.now())
      .then(function(response) { return response.json(); })
      .then(function(data) {
        if (data.success) {
          updateProgressRing('ring-cpu', data.cpu, '#' + data.cpuColor);
          updateProgressRing('ring-mem', data.mem, '#' + data.memColor);
          updateProgressRing('ring-root', data.rootUsage, '#' + data.rootUsageColor);
          updateProgressRing('ring-data', data.dataUsage, '#' + data.dataUsageColor);
          updateProgressRing('ring-archive', data.archiveUsage, '#' + data.archiveUsageColor);
          updateProgressRing('ring-vmail', data.vmailUsage, '#' + data.vmailUsageColor);
          updateProgressRing('ring-nextcloud', data.nextcloudUsage, '#' + data.nextcloudUsageColor);
        }
      })
      .catch(function(error) {
        console.log('Error fetching system resources:', error);
      });
  }

  // Initialize rings on DOM ready
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initProgressRings);
  } else {
    initProgressRings();
  }

  // Auto-refresh every 10 seconds
  setInterval(refreshSystemResources, 10000);
})();
</script>

<!-- Message Statistics Script (Vanilla JS) -->
<script>
(function() {
  var messageStatsChart = null;
  var currentPeriod = '24';
  var currentView = 'type';
  var lastMessageData = null;

  // Function to fetch and update message statistics
  function refreshMessageStats(period) {
    if (period) currentPeriod = period;

    fetch('/admin/2/api/get_message_stats.cfm?period=' + currentPeriod + '&tz=' + new Date().getTimezoneOffset() + '&_=' + Date.now())
      .then(function(response) { return response.json(); })
      .then(function(data) {
        if (data.success) {
          // Update text values with limited indicator
          var totalText = data.total.toLocaleString();
          if (data.limited) {
            totalText += '+';
          }
          document.getElementById('stat-total').textContent = totalText;
          document.getElementById('stat-clean').textContent = data.clean.toLocaleString();
          document.getElementById('stat-spam').textContent = data.spam.toLocaleString();
          document.getElementById('stat-virus').textContent = data.virus.toLocaleString();
          document.getElementById('stat-banned').textContent = data.banned.toLocaleString();
          document.getElementById('stat-badheader').textContent = data.badHeader.toLocaleString();
          document.getElementById('stat-other').textContent = data.other.toLocaleString();
          document.getElementById('stat-inbound').textContent = (data.inbound || 0).toLocaleString();
          document.getElementById('stat-outbound').textContent = (data.outbound || 0).toLocaleString();

          // Show/hide limited note
          var limitNote = document.getElementById('stat-limit-note');
          if (limitNote) {
            limitNote.style.display = data.limited ? 'block' : 'none';
          }

          // Update chart
          updateMessageChart(data);
        }
      })
      .catch(function(error) {
        console.log('Error fetching message stats:', error);
      });
  }

  // Function to create/update the chart.
  // Multi-series line chart: one line per message type over time. Clean is
  // usually 10-100x every other type, so it gets its own right-hand axis;
  // on a shared axis it would flatten spam and virus spikes into the floor.
  // The counts table beside the chart is the legend (same colours).
  var messageSeriesDefs = [
    { key: 'clean',     label: 'Clean',      color: '#28a745', axis: 'yClean' },
    { key: 'spam',      label: 'Spam',       color: '#ffc107', axis: 'y' },
    { key: 'virus',     label: 'Virus',      color: '#dc3545', axis: 'y' },
    { key: 'banned',    label: 'Banned',     color: '#6c757d', axis: 'y' },
    { key: 'badHeader', label: 'Bad Header', color: '#343a40', axis: 'y' },
    { key: 'other',     label: 'Other',      color: '#17a2b8', axis: 'y' }
  ];

  function formatBucketLabel(unixSeconds, bucketSeconds) {
    var d = new Date(unixSeconds * 1000);
    if (bucketSeconds >= 86400) {
      return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
    }
    if (bucketSeconds >= 21600) {
      return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) + ' ' +
             d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
    }
    return d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
  }

  // By direction (#437): inbound and outbound share one axis; they are of
  // the same order of magnitude, unlike clean vs everything else.
  var directionSeriesDefs = [
    { key: 'inbound',  label: 'Inbound',  color: '#0d6efd' },
    { key: 'outbound', label: 'Outbound', color: '#6f42c1' }
  ];

  function updateMessageChart(data) {
    var canvas = document.getElementById('messageStatsChart');
    if (!canvas) return;
    lastMessageData = data;

    // Ensure Chart.js is available
    if (typeof Chart === 'undefined') {
      console.log('Chart.js not loaded yet');
      return;
    }

    var buckets = data.buckets || [];
    var series = data.series || {};
    var labels = buckets.map(function(t) { return formatBucketLabel(t, data.bucketSeconds); });

    var byDirection = currentView === 'direction';
    var direction = data.direction || {};
    var chartData = byDirection ? {
      labels: labels,
      datasets: directionSeriesDefs.map(function(def) {
        return {
          label: def.label,
          data: direction[def.key] || [],
          borderColor: def.color,
          backgroundColor: def.color,
          yAxisID: 'y',
          borderWidth: 2.5,
          pointRadius: buckets.length > 24 ? 0 : 2,
          pointHoverRadius: 4,
          tension: 0.25,
          fill: false
        };
      })
    } : {
      labels: labels,
      datasets: messageSeriesDefs.map(function(def) {
        return {
          label: def.label,
          data: series[def.key] || [],
          borderColor: def.color,
          backgroundColor: def.color,
          yAxisID: def.axis,
          borderWidth: def.key === 'clean' ? 2.5 : 2,
          pointRadius: buckets.length > 24 ? 0 : 2,
          pointHoverRadius: 4,
          tension: 0.25,
          fill: false
        };
      })
    };

    var chartOptions = {
      responsive: true,
      maintainAspectRatio: false,
      interaction: { mode: 'index', intersect: false },
      plugins: {
        legend: { display: false },
        tooltip: {
          callbacks: {
            label: function(context) {
              return context.dataset.label + ': ' + (context.raw || 0).toLocaleString();
            }
          }
        }
      },
      scales: {
        x: {
          ticks: { autoSkip: true, maxTicksLimit: 8, maxRotation: 0 }
        },
        y: {
          position: 'left',
          beginAtZero: true,
          ticks: { precision: 0 },
          title: { display: true, text: byDirection ? 'Messages' : 'Spam / Virus / Other' }
        },
        yClean: {
          display: !byDirection,
          position: 'right',
          beginAtZero: true,
          ticks: { precision: 0, color: '#28a745' },
          title: { display: true, text: 'Clean', color: '#28a745' },
          grid: { drawOnChartArea: false }
        }
      }
    };

    if (messageStatsChart) {
      // Update existing chart
      messageStatsChart.data = chartData;
      messageStatsChart.options = chartOptions;
      messageStatsChart.update();
    } else {
      // Create new chart
      messageStatsChart = new Chart(canvas.getContext('2d'), {
        type: 'line',
        data: chartData,
        options: chartOptions
      });
    }
  }

  // Initialize message stats functionality
  function initMessageStats() {
    // Handle period selector change
    var periodSelect = document.getElementById('messagePeriodSelect');
    if (periodSelect) {
      periodSelect.addEventListener('change', function() {
        refreshMessageStats(this.value);
      });
    }

    document.querySelectorAll('input[name="messageView"]').forEach(function(el) {
      el.addEventListener('change', function() {
        currentView = this.value;
        if (lastMessageData) { updateMessageChart(lastMessageData); }
      });
    });

    // Initial load of message stats immediately
    refreshMessageStats();

    // Auto-refresh message stats every 60 seconds
    setInterval(function() { refreshMessageStats(); }, 60000);

    // Top Spam (#438) and Certificates (#439)
    function escHtml(v) {
      return String(v == null ? '' : v).replace(/[&<>"']/g, function(c) {
        return {'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c];
      });
    }
    function spamRows(list, withInside) {
      if (!list || !list.length) {
        return '<tr><td colspan="2" class="text-muted">No spam in this period</td></tr>';
      }
      return list.map(function(r) {
        var badge = (withInside && r.fromInside > 0)
          ? ' <span class="badge text-bg-danger" title="' + r.fromInside + ' sent from inside">Sent from inside</span>' : '';
        return '<tr><td class="text-break">' + escHtml(r.address) + badge + '</td><td class="text-end">' + Number(r.count).toLocaleString() + '</td></tr>';
      }).join('');
    }
    function refreshTopSpam() {
      var period = document.getElementById('topSpamPeriodSelect').value;
      fetch('/admin/2/api/get_top_spam.cfm?period=' + encodeURIComponent(period) + '&_=' + Date.now())
        .then(function(r) { return r.json(); })
        .then(function(raw) {
          var data = raw;
          var s = document.getElementById('topSpamSenders');
          var rc = document.getElementById('topSpamRecipients');
          if (!data.success) {
            s.innerHTML = rc.innerHTML = '<tr><td colspan="2" class="text-muted">' + escHtml(data.error) + '</td></tr>';
            return;
          }
          s.innerHTML = spamRows(data.senders, true);
          rc.innerHTML = spamRows(data.recipients, false);
          if (data.historyUrl) { document.getElementById('topSpamHistoryLink').href = data.historyUrl; }
        })
        .catch(function() {});
    }
    function refreshCertExpiry() {
      fetch('/admin/2/api/get_certificate_expiry.cfm?_=' + Date.now())
        .then(function(r) { return r.json(); })
        .then(function(raw) {
          var data = raw;
          var body = document.getElementById('certExpiryRows');
          if (!data.success) {
            body.innerHTML = '<tr><td colspan="2" class="text-muted">' + escHtml(data.error) + '</td></tr>';
            return;
          }
          if (!data.certificates || !data.certificates.length) {
            body.innerHTML = '<tr><td colspan="2" class="text-muted">No certificates</td></tr>';
            return;
          }
          var badges = {
            ok: 'text-bg-success', warning: 'text-bg-warning', danger: 'text-bg-danger', expired: 'text-bg-danger',
            pending: 'text-bg-secondary', error: 'text-bg-secondary', na: 'text-bg-secondary'
          };
          body.innerHTML = data.certificates.map(function(c) {
            var when;
            if (c.state === 'expired') { when = 'Expired'; }
            else if (c.state === 'pending') { when = 'Pending'; }
            else if (c.state === 'error') { when = 'Unreadable'; }
            else if (c.state === 'na') { when = 'N/A'; }
            else { when = c.daysLeft + (c.daysLeft === 1 ? ' day' : ' days'); }
            var used = (c.usedFor && c.usedFor.length) ? '<br><small class="text-muted">' + c.usedFor.map(escHtml).join(', ') + '</small>' : '';
            return '<tr><td class="text-break">' + escHtml(c.name || c.domain) + ' <span class="badge text-bg-light border">' + escHtml(c.type) + '</span>' + used +
              '</td><td class="text-end"><span class="badge ' + (badges[c.state] || 'text-bg-secondary') + '" title="' + escHtml(c.expires) + '">' + when + '</span></td></tr>';
          }).join('');
        })
        .catch(function() {});
    }
    document.getElementById('topSpamPeriodSelect').addEventListener('change', refreshTopSpam);
    refreshTopSpam();
    refreshCertExpiry();
    setInterval(refreshTopSpam, 300000);
    setInterval(refreshCertExpiry, 3600000);
  }

  // Wait for DOM to be ready before initializing
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initMessageStats);
  } else {
    initMessageStats();
  }
})();
</script>

<!-- ./wrapper -->


</body>







</html>
