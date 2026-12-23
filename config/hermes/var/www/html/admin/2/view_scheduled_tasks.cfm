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

<!---
SCHEDULED TASKS ADMIN PAGE

Reads the pre-existing ofelia_jobs table (source of truth for every
Ofelia job) and lets admins trigger one-off "Run Now" runs.

Important schema conventions this page respects:
  - job_name : stores the full "[job-exec \"name\"]" header as used
              by Ofelia. The display-friendly name is the text
              between the quotes.
  - active   : '1' = enabled, '2' = disabled (VARCHAR, not boolean).
  - type     : category (system, dmarc, pushover, malware_feeds, ...).

Writing to the table is handled by inc/ofelia_generate_config.cfm
which renders /etc/ofelia/config.ini and restarts hermes_ofelia. We
do NOT write here — enable/disable/edit is future tier work.
--->

<html lang="en">

<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes SEG | Scheduled Tasks</title>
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
            <h1 class="m-0">System - Scheduled Tasks</h1>
          </div>
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="index.cfm">Home</a></li>
              <li class="breadcrumb-item">System</li>
              <li class="breadcrumb-item active">Scheduled Tasks</li>
            </ol>
          </div>
        </div>
      </div>
    </div>

    <div class="app-content">
      <div class="container-fluid">

<cfquery name="getJobs" datasource="hermes">
    SELECT job_name, description, schedule, command, container, active, type, no_overlap
    FROM ofelia_jobs
    ORDER BY type, job_name
</cfquery>

<!--- Schedule parsing, building, floors and the human-readable form (#343).
     Shared with inc/save_ofelia_schedule_action.cfm. --->
<cfinclude template="./inc/ofelia_schedule_functions.cfm">

<cfquery name="getLastRuns" datasource="hermes">
    SELECT job_name, MAX(triggered_at) AS last_run_at
    FROM scheduled_job_runs
    GROUP BY job_name
</cfquery>

<cfset lastRunMap = {}>
<cfloop query="getLastRuns">
    <cfset lastRunMap[getLastRuns.job_name] = getLastRuns.last_run_at>
</cfloop>

<!-- Info callout -->
<div class="alert alert-info alert-dismissible">
  <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
  <h5><i class="icon fas fa-info-circle"></i> About Scheduled Tasks</h5>
  <p class="mb-1">Hermes uses <strong>Ofelia</strong> to run periodic maintenance jobs (certificate renewal, quarantine notifications, DMARC reports, intrusion-prevention validation, etc.). This page lists every job in the <code>ofelia_jobs</code> table and lets you trigger a one-off run on demand.</p>
  <ul class="mb-1">
    <li><strong>Status toggle</strong> &mdash; flip the switch to enable/disable a job. Changes are written to <code>ofelia_jobs.active</code> and <code>/etc/ofelia/config.ini</code> is regenerated and <code>hermes_ofelia</code> is restarted immediately. <span class="badge bg-success">Enabled</span> jobs run on schedule; <span class="badge bg-secondary">Disabled</span> jobs stay in the config (commented out) but are skipped by Ofelia.</li>
    <li><strong>Edit schedule</strong>: the button next to a schedule changes when the task runs: <strong>Every</strong> a number of seconds, minutes or hours, <strong>Daily at</strong> a time, or <strong>Hourly at</strong> a minute. The change applies straight away, the same way as the toggle.</li>
    <li><strong>Run Now</strong> &mdash; executes the job's command immediately, independent of the schedule. Works for both enabled and disabled jobs.</li>
    <li><strong>Last Run</strong> &mdash; shows the most recent <strong>manually-triggered</strong> run from this page. Ofelia's own scheduled executions are not recorded here.</li>
  </ul>
  <p class="mb-0"><small>The <code>hermes-fangfrisch-refresh</code> schedule is set on the Malware Feeds page. Commands and new tasks are not edited here.</small></p>
</div>

<!-- Jobs table -->
<div class="card">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-clock me-2"></i>Scheduled Tasks (<cfoutput>#getJobs.recordcount#</cfoutput>)</h3>
    <!--- Ofelia reads a rendered file, not this table, so a change made here or
         in the database does nothing until the render runs. Until now the only
         ways to trigger it from the console were side effects of unrelated
         work, toggling a job off and on or saving SPF, DMARC, ACME or malware
         feed settings, and outside the console it meant a docker exec. --->
    <div class="card-tools">
      <button type="button" class="btn btn-sm btn-outline-primary" id="regenScheduleBtn">
        <i class="fas fa-sync-alt me-1"></i>Apply Schedule
      </button>
    </div>
  </div>
  <div class="card-body">
    <cfif getJobs.recordcount EQ 0>
      <div class="alert alert-warning mb-0">
        <i class="fas fa-exclamation-triangle"></i> The <code>ofelia_jobs</code> table is empty. Seeds normally come from the install migration; if it's truly empty, consult the install script or re-run schema updates.
      </div>
    <cfelse>
      <div class="table-responsive">
      <table id="scheduledTasksTable" class="table table-bordered table-striped" style="width:100%">
        <thead>
          <tr>
            <th>Name</th>
            <th>Purpose</th>
            <th>Type</th>
            <th>Schedule</th>
            <th>Container</th>
            <th>Command</th>
            <th>Status</th>
            <th>Last Run (manual)</th>
            <th>Actions</th>
          </tr>
        </thead>
        <tbody>
          <cfoutput query="getJobs">
            <cfset displayName = REReplace(job_name, "^\[job-exec\s+""([^""]+)"".*$", "\1")>
            <tr>
              <td><code>#HTMLEditFormat(displayName)#</code></td>
              <!--- What the job is for. Until this column existed the page
                    showed a name, a schedule and a command, so working out
                    whether a job was safe to switch off meant finding the
                    script or endpoint it called and reading that. --->
              <td style="min-width:320px;">
                <cfif Len(Trim(description))>
                  <small>#HTMLEditFormat(description)#</small>
                <cfelse>
                  <small class="text-muted fst-italic">No description recorded</small>
                </cfif>
              </td>
              <td><small>#HTMLEditFormat(type)#</small></td>
              <td class="text-nowrap">
                <cfset sp = parseOfeliaSchedule(schedule)>
                <span class="sched-human" title="Raw: #HTMLEditFormat(schedule)#">#HTMLEditFormat(humanizeOfeliaSchedule(schedule))#</span>
                <cfif StructKeyExists(ofeliaScheduleOwners, displayName)>
                  <br><small class="text-muted">Set on the <a href="#ofeliaScheduleOwners[displayName].page#">#HTMLEditFormat(ofeliaScheduleOwners[displayName].label)#</a> page</small>
                <cfelseif sp.shape EQ "other">
                  <br><small class="text-muted">Set outside the console; not editable here</small>
                <cfelse>
                  <button type="button" class="btn btn-sm btn-outline-secondary ms-1 edit-schedule-btn"
                          title="Change when this task runs"
                          data-job-name="#HTMLEditFormat(job_name)#"
                          data-display-name="#HTMLEditFormat(displayName)#"
                          data-shape="#sp.shape#" data-n="#sp.n#" data-unit="#sp.unit#"
                          data-hh="#sp.hh#" data-mm="#sp.mm#"
                          data-floor="#ofeliaFloorSeconds(displayName)#">
                    <i class="fas fa-edit"></i>
                  </button>
                </cfif>
              </td>
              <td>#HTMLEditFormat(container)#</td>
              <td><small style="word-break: break-all;"><code>#HTMLEditFormat(command)#</code></small></td>
              <td>
                <div class="form-check form-switch d-inline-block me-2">
                  <input class="form-check-input job-toggle"
                         type="checkbox"
                         role="switch"
                         id="toggle-#hash(job_name)#"
                         data-job-name="#HTMLEditFormat(job_name)#"
                         data-display-name="#HTMLEditFormat(displayName)#"
                         <cfif Trim(active) EQ "1">checked</cfif>>
                  <label class="form-check-label" for="toggle-#hash(job_name)#">
                    <span class="toggle-state-label">
                      <cfif Trim(active) EQ "1">
                        <span class="badge bg-success">Enabled</span>
                      <cfelse>
                        <span class="badge bg-secondary">Disabled</span>
                      </cfif>
                    </span>
                  </label>
                </div>
              </td>
              <td>
                <cfif StructKeyExists(lastRunMap, job_name)>
                  <small>#DateFormat(lastRunMap[job_name], "yyyy-mm-dd")# #TimeFormat(lastRunMap[job_name], "HH:mm:ss")#</small>
                <cfelse>
                  <small class="text-muted">&mdash;</small>
                </cfif>
              </td>
              <td>
                <button type="button"
                        class="btn btn-sm btn-primary run-now-btn text-nowrap"
                        data-job-name="#HTMLEditFormat(job_name)#"
                        data-display-name="#HTMLEditFormat(displayName)#">
                  <i class="fas fa-play"></i> Run Now
                </button>
              </td>
            </tr>
          </cfoutput>
        </tbody>
      </table>
      </div>
    </cfif>
  </div>
</div>

<!-- Edit schedule modal (#343) -->
<div class="modal fade" id="editScheduleModal" tabindex="-1">
  <div class="modal-dialog">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title"><i class="fas fa-clock me-2"></i>Schedule: <code id="esName"></code></h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
      </div>
      <div class="modal-body">
        <div class="form-check mb-2">
          <input class="form-check-input es-shape" type="radio" name="esShape" id="esShapeInterval" value="interval">
          <label class="form-check-label" for="esShapeInterval"><strong>Every</strong></label>
          <div class="d-flex gap-2 mt-1">
            <input type="number" class="form-control form-control-sm" id="esN" min="1" max="999999" step="1" style="width:7rem">
            <select class="form-select form-select-sm" id="esUnit" style="width:9rem">
              <option value="s">seconds</option>
              <option value="m">minutes</option>
              <option value="h">hours</option>
            </select>
          </div>
        </div>
        <div class="form-check mb-2">
          <input class="form-check-input es-shape" type="radio" name="esShape" id="esShapeDaily" value="daily">
          <label class="form-check-label" for="esShapeDaily"><strong>Daily at</strong> (HH:MM, server time)</label>
          <div class="mt-1"><input type="time" class="form-control form-control-sm" id="esTime" style="width:9rem"></div>
        </div>
        <div class="form-check mb-3">
          <input class="form-check-input es-shape" type="radio" name="esShape" id="esShapeHourly" value="hourly">
          <label class="form-check-label" for="esShapeHourly"><strong>Hourly at minute</strong></label>
          <div class="mt-1"><input type="number" class="form-control form-control-sm" id="esMinute" min="0" max="59" step="1" style="width:7rem"></div>
        </div>
        <small class="text-muted" id="esFloorNote"></small>
        <div class="alert alert-danger mt-3 mb-0 d-none" id="esError"></div>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
        <button type="button" class="btn btn-primary" id="esSave"><i class="fas fa-save me-1"></i>Save</button>
      </div>
    </div>
  </div>
</div>

<!-- Run Now result modal -->
<div class="modal fade" id="runResultModal" tabindex="-1">
  <div class="modal-dialog modal-lg">
    <div class="modal-content">
      <div class="modal-header">
        <h5 class="modal-title">
          <i class="fas fa-play me-2"></i>Run Now: <span id="runResultJobName"></span>
        </h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
      </div>
      <div class="modal-body">
        <div id="runResultRunning" class="text-center py-4">
          <div class="spinner-border text-primary" role="status">
            <span class="visually-hidden">Running...</span>
          </div>
          <p class="mt-3 mb-0 text-muted">Executing job... this may take a few seconds.</p>
        </div>

        <div id="runResultSummary" style="display:none;">
          <div class="row mb-3">
            <div class="col-md-4">
              <strong>Status:</strong>
              <span id="runResultStatus"></span>
            </div>
            <div class="col-md-4">
              <strong>Duration:</strong>
              <span id="runResultDuration"></span>
            </div>
            <div class="col-md-4">
              <strong>Exit code:</strong>
              <code id="runResultExitCode"></code>
            </div>
          </div>
          <label class="form-label"><strong>Output</strong></label>
          <pre id="runResultOutput" style="background:##f8f9fa; padding:10px; max-height:400px; overflow:auto; font-size:12px; white-space: pre-wrap; word-break: break-all;"></pre>
        </div>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Close</button>
      </div>
    </div>
  </div>
</div>

      </div>
    </div>
  </main>

  <cfinclude template="./inc/main_footer.cfm" />

</div>

</body>

<script>
  $(document).ready(function() {
    $('#scheduledTasksTable').DataTable({
      "order": [[0, "asc"]],
      "pageLength": 25,
      "stateSave": true,
      // 0 Name, 1 Purpose, 2 Type, 3 Schedule, 4 Container, 5 Command,
      // 6 Status, 7 Last Run, 8 Actions. Purpose was inserted at 1, which
      // moved Command from 4 to 5 and Actions from 7 to 8. Sorting by a
      // sentence or by a button is meaningless, so neither is orderable.
      // stateSave persists the sort by index, but DataTables discards a saved
      // state whose column count differs and this table went from 8 columns
      // to 9, so an old state is dropped on its own.
      "columnDefs": [
        { "orderable": false, "targets": [1, 5, 8] }
      ]
    });

    // Re-render /etc/ofelia/config.ini from this table and restart the
    // scheduler. The same generator the toggle uses, so there is one render
    // path rather than two.
    $('#regenScheduleBtn').on('click', function() {
      var $b = $(this).prop('disabled', true);
      var original = $b.html();
      $b.html('<i class="fas fa-spinner fa-spin me-1"></i>Applying...');
      $.post('./inc/regen_ofelia_schedule_action.cfm')
        .done(function(data) {
          var r = (typeof data === 'string') ? JSON.parse(data) : data;
          if (r.success) {
            $b.removeClass('btn-outline-primary').addClass('btn-success')
              .html('<i class="fas fa-check me-1"></i>Applied (' + r.jobs + ' active)');
            setTimeout(function() {
              $b.removeClass('btn-success').addClass('btn-outline-primary')
                .html(original).prop('disabled', false);
            }, 4000);
          } else {
            $b.removeClass('btn-outline-primary').addClass('btn-danger')
              .html('<i class="fas fa-times me-1"></i>Failed');
            alert('Could not apply the schedule: ' + (r.error || 'unknown error'));
            setTimeout(function() {
              $b.removeClass('btn-danger').addClass('btn-outline-primary')
                .html(original).prop('disabled', false);
            }, 4000);
          }
        })
        .fail(function() {
          $b.removeClass('btn-outline-primary').addClass('btn-danger')
            .html('<i class="fas fa-times me-1"></i>Failed').prop('disabled', false);
          alert('Could not reach the server to apply the schedule.');
        });
    });

    // Jobs where disabling could cause operational pain — prompt for confirmation.
    // Names here should match the display-friendly (between-quotes) form.
    // Why each of these matters, so the confirmation can say something true
    // about the job being disabled. The list used to recite the same four
    // reasons whatever you clicked, which stopped being accurate the moment
    // anything else was added to it.
    var criticalReasons = {
      'renew-acme-certificate':
        'the certificate will expire, breaking the console and TLS on SMTP',
      'hermes-update-check':
        'the dashboard will stop telling you about new releases',
      'hermes-process-cert-queue':
        'new users will wait for S/MIME certificates and PGP keys that never arrive',
      'hermes-quarantine-notify':
        'recipients will never be told about their quarantined mail',
      'hermes-message-cleanup':
        'old System Logs entries will never be deleted and the log database will grow until the disk is full, which defers all mail',
      'hermes-archive-cleanup':
        'archived mail will never be deleted and the archive disk will fill, which defers all mail',
      'hermes-health-check-disk':
        'nobody will be warned when a disk is filling up, and a full disk defers all mail',
      'hermes-health-check-mailqueue':
        'nobody will be warned when outbound mail stops being delivered and piles up in the queue',
      'hermes-service-log-rotate':
        'every service log in the stack will grow without limit and fill the disk, which defers all mail'
    };

    var criticalJobs = [
      'renew-acme-certificate',
      'hermes-update-check',
      'hermes-process-cert-queue',
      'hermes-quarantine-notify',
      // These exist to stop a disk filling up, and a full disk defers all mail.
      'hermes-message-cleanup',
      'hermes-archive-cleanup',
      'hermes-health-check-disk',
      'hermes-health-check-mailqueue',
      // Same class again: no Hermes image runs cron, so nothing else bounds
      // any of the eight log volumes this one covers.
      'hermes-service-log-rotate'
    ];

    // Edit schedule (#343). The server rebuilds and validates the schedule
    // from these fields; the checks here only save a round trip.
    var esBtn = null;
    function esFloorText(sec) {
      if (sec % 3600 === 0) return (sec / 3600) + (sec === 3600 ? ' hour' : ' hours');
      if (sec % 60 === 0) return (sec / 60) + (sec === 60 ? ' minute' : ' minutes');
      return sec + ' seconds';
    }
    function esShowError(msg) { $('#esError').text(msg).removeClass('d-none'); }
    $('#scheduledTasksTable').on('click', '.edit-schedule-btn', function() {
      esBtn = $(this);
      var d = esBtn.data();
      $('#esName').text(d.displayName);
      $('#esError').addClass('d-none').text('');
      $('#esN').val(d.shape === 'interval' ? d.n : '');
      $('#esUnit').val(d.shape === 'interval' ? d.unit : 'm');
      var hh = (d.hh === '' ? 2 : d.hh), mm = (d.mm === '' ? 0 : d.mm);
      $('#esTime').val(String(hh).padStart(2, '0') + ':' + String(mm).padStart(2, '0'));
      $('#esMinute').val(d.shape === 'hourly' ? d.mm : '');
      $('input[name=esShape][value=' + d.shape + ']').prop('checked', true);
      $('#esFloorNote').text('Shortest interval for this task: ' + esFloorText(Number(d.floor)) + '. Longest: 24 hours.');
      bootstrap.Modal.getOrCreateInstance(document.getElementById('editScheduleModal')).show();
    });
    $('#esN, #esUnit').on('focus change', function() { $('#esShapeInterval').prop('checked', true); });
    $('#esTime').on('focus change', function() { $('#esShapeDaily').prop('checked', true); });
    $('#esMinute').on('focus change', function() { $('#esShapeHourly').prop('checked', true); });
    $('#esSave').on('click', function() {
      if (!esBtn) return;
      var d = esBtn.data();
      var shape = $('input[name=esShape]:checked').val();
      var payload = { job_name: d.jobName, shape: shape };
      var label = '';
      $('#esError').addClass('d-none');
      if (shape === 'interval') {
        var n = $('#esN').val(), unit = $('#esUnit').val();
        if (!/^[0-9]{1,6}$/.test(n)) { esShowError('Enter a whole number.'); return; }
        var sec = Number(n) * ({ s: 1, m: 60, h: 3600 })[unit];
        if (sec < Number(d.floor)) { esShowError('This task can run at most every ' + esFloorText(Number(d.floor)) + '.'); return; }
        if (sec > 86400) { esShowError('An interval can be at most 24 hours. Use Daily at for a daily run.'); return; }
        payload.n = n; payload.unit = unit;
        label = 'every ' + n + ' ' + $('#esUnit option:selected').text();
      } else if (shape === 'daily') {
        var t = $('#esTime').val();
        if (!/^[0-9]{2}:[0-9]{2}$/.test(t)) { esShowError('Enter a time as HH:MM.'); return; }
        payload.hh = t.split(':')[0]; payload.mm = t.split(':')[1];
        label = 'daily at ' + t;
      } else if (shape === 'hourly') {
        var mi = $('#esMinute').val();
        if (!/^[0-9]{1,2}$/.test(mi) || Number(mi) > 59) { esShowError('Enter a minute from 0 to 59.'); return; }
        payload.mm = mi;
        label = 'hourly at minute ' + String(mi).padStart(2, '0');
      } else {
        esShowError('Choose Every, Daily at or Hourly at.'); return;
      }
      // Same confirmation list as disabling: these tasks protect the system.
      if (criticalJobs.indexOf(d.displayName) !== -1) {
        var why = criticalReasons[d.displayName] || 'this task is core to Hermes operation';
        if (!confirm('Run ' + d.displayName + ' ' + label + '?\n\nIf this task stops running, ' + why + '.')) return;
      }
      var $save = $(this).prop('disabled', true);
      $.post('./inc/save_ofelia_schedule_action.cfm', payload)
        .done(function(data) {
          if (data && data.success) {
            esBtn.closest('td').find('.sched-human').text(data.human).attr('title', 'Raw: ' + data.schedule);
            esBtn.data({ shape: shape, n: payload.n || '', unit: payload.unit || '',
                         hh: payload.hh !== undefined ? Number(payload.hh) : '', mm: payload.mm !== undefined ? Number(payload.mm) : '' });
            bootstrap.Modal.getOrCreateInstance(document.getElementById('editScheduleModal')).hide();
          } else {
            esShowError((data && data.error) || 'The schedule was not saved.');
          }
        })
        .fail(function() { esShowError('The schedule was not saved: the server did not answer.'); })
        .always(function() { $save.prop('disabled', false); });
    });

    // Enable/disable toggle handler
    $('#scheduledTasksTable').on('change', '.job-toggle', function() {
      var $toggle = $(this);
      var jobName = $toggle.data('job-name');
      var displayName = $toggle.data('display-name');
      var newState = $toggle.is(':checked') ? '1' : '2';
      var labelSpan = $toggle.closest('.form-switch').find('.toggle-state-label');
      var originallyChecked = !$toggle.is(':checked');  // pre-change state

      // Warn when disabling a job on the critical list.
      if (newState === '2' && criticalJobs.indexOf(displayName) !== -1) {
        var why = criticalReasons[displayName] || 'this task is core to Hermes operation';
        if (!confirm(
          'Disable "' + displayName + '"?\n\n' +
          'If you do, ' + why + '.\n\nContinue?'
        )) {
          $toggle.prop('checked', originallyChecked);
          return;
        }
      }

      // Disable the toggle while the request is in flight
      $toggle.prop('disabled', true);
      labelSpan.html('<span class="badge bg-warning text-dark">Saving...</span>');

      $.post('./inc/toggle_ofelia_job_action.cfm', { job_name: jobName, new_state: newState })
        .done(function(data) {
          var r = (typeof data === 'string') ? JSON.parse(data) : data;
          if (r.success) {
            if (newState === '1') {
              labelSpan.html('<span class="badge bg-success">Enabled</span>');
            } else {
              labelSpan.html('<span class="badge bg-secondary">Disabled</span>');
            }
          } else {
            // Revert toggle and show error
            $toggle.prop('checked', originallyChecked);
            labelSpan.html(originallyChecked
              ? '<span class="badge bg-success">Enabled</span>'
              : '<span class="badge bg-secondary">Disabled</span>');
            alert('Toggle failed: ' + (r.error || 'unknown error'));
          }
        })
        .fail(function(xhr) {
          $toggle.prop('checked', originallyChecked);
          labelSpan.html(originallyChecked
            ? '<span class="badge bg-success">Enabled</span>'
            : '<span class="badge bg-secondary">Disabled</span>');
          alert('Toggle request failed: HTTP ' + xhr.status);
        })
        .always(function() {
          $toggle.prop('disabled', false);
        });
    });

    $('#scheduledTasksTable').on('click', '.run-now-btn', function() {
      var jobName = $(this).data('job-name');
      var displayName = $(this).data('display-name');
      $('#runResultJobName').text(displayName);
      $('#runResultRunning').show();
      $('#runResultSummary').hide();
      new bootstrap.Modal(document.getElementById('runResultModal')).show();

      $.post('./inc/run_scheduled_task_action.cfm', { job_name: jobName })
        .done(function(data) {
          var r = (typeof data === 'string') ? JSON.parse(data) : data;
          $('#runResultRunning').hide();
          $('#runResultSummary').show();
          if (r.success) {
            $('#runResultStatus').html('<span class="badge bg-success">Success</span>');
          } else {
            $('#runResultStatus').html('<span class="badge bg-danger">Failed</span>' + (r.error ? ' <small class="text-danger ms-2">' + $('<div>').text(r.error).html() + '</small>' : ''));
          }
          $('#runResultDuration').text((r.duration_ms || 0) + ' ms');
          $('#runResultExitCode').text(r.exit_code || '—');
          $('#runResultOutput').text(r.output_summary || '(no output)');
          $('#runResultModal').one('hidden.bs.modal', function() { location.reload(); });
        })
        .fail(function(xhr) {
          $('#runResultRunning').hide();
          $('#runResultSummary').show();
          $('#runResultStatus').html('<span class="badge bg-danger">Request failed</span>');
          $('#runResultDuration').text('—');
          $('#runResultExitCode').text('—');
          $('#runResultOutput').text('HTTP ' + xhr.status + ': ' + xhr.statusText + '\n\n' + xhr.responseText);
        });
    });
  });
</script>

</html>
