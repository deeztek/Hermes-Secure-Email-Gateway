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
<!--- DETAILED MESSAGE PROCESSING LOGGING CARD (#333), included by view_system_logs.cfm --->
<cfinclude template="get_detailed_logging.cfm">

<div class="card card-primary card-outline mb-4" id="detailedLogging">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-search-plus"></i> Detailed Message Processing Logging</h3>
  </div>
  <div class="card-body">
    <cfoutput>
    <cfif StructKeyExists(session, "dlMsg") AND Len(session.dlMsg)>
      <div class="alert alert-#encodeForHTMLAttribute(session.dlMsgType)# alert-dismissible">
        <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
        #encodeForHTML(session.dlMsg)#
      </div>
      <cfset StructDelete(session, "dlMsg")>
      <cfset StructDelete(session, "dlMsgType")>
    </cfif>
    <p class="mb-3">
      Logs why a disclaimer, signature, external banner or Link Guard step did
      not apply to a message, plus one summary line per message. Every body
      milter line names the message's queue ID and Message-ID, so a message's
      lines can be found from <strong>Message History</strong> with its
      <strong>Processing Log</strong> button. Detailed logging adds 3 to 6 lines
      per message and turns itself off after the time you choose.
    </p>
    <p class="mb-3">
      <strong>Status:</strong>
      <cfif dlOn>
        <span class="badge text-bg-warning">On</span> until #dlUntilText#
      <cfelse>
        <span class="badge text-bg-secondary">Off</span>
      </cfif>
      <a href="view_system_logs.cfm?facility=body_milter" class="ms-3">Show body milter lines</a>
    </p>
    <form method="post" autocomplete="off" class="row g-2 align-items-end">
      <div class="col-auto">
        <label class="form-label" for="dl_hours"><strong>Duration</strong></label>
        <select class="form-select" name="dl_hours" id="dl_hours">
          <cfloop list="#dlDurations#" index="h">
            <option value="#h#">#h# hour<cfif h GT 1>s</cfif></option>
          </cfloop>
        </select>
      </div>
      <div class="col-auto">
        <button type="submit" name="action" value="detailed_logging_on" class="btn btn-primary">
          <i class="fas fa-play"></i> <cfif dlOn>Restart Timer<cfelse>Turn On</cfif>
        </button>
        <cfif dlOn>
          <button type="submit" name="action" value="detailed_logging_off" class="btn btn-secondary">
            <i class="fas fa-stop"></i> Turn Off
          </button>
        </cfif>
      </div>
    </form>
    <p class="text-muted small mt-2 mb-0">
      Takes effect with the next message; no restart needed.
      <cfif dlOn><strong>Restart Timer</strong> sets a new end time, counted from now, for the duration chosen.</cfif>
    </p>
    </cfoutput>
  </div>
</div>
