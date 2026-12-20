<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
This file is part of Hermes Secure Email Gateway Pro Edition.
Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.
You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->
<!--- REMOTE SYSLOG CARD (#435), included by view_system_logs.cfm --->
<cfset fwdIsPro = isDefined("session.edition") AND session.edition EQ "Pro">
<cfif fwdIsPro>
    <cfinclude template="get_syslog_forward_settings.cfm">
    <!--- values from a refused save, so nothing has to be typed again --->
    <cfset fv = {enabled = fwdGet("enabled", "0") EQ "1", host = fwdHost, port = fwdPort,
                 protocol = fwdProtocol, format = fwdFormat, tls_check = fwdTlsCheck}>
    <cfif StructKeyExists(session, "fwdForm") AND IsStruct(session.fwdForm)>
        <cfset StructAppend(fv, session.fwdForm, true)>
        <cfset StructDelete(session, "fwdForm")>
    </cfif>
</cfif>
<!--- Collapsed unless there is a save or test result to show --->
<cfset fwdOpen = fwdIsPro AND StructKeyExists(session, "fwdMsg") AND Len(session.fwdMsg)>

<div class="card card-primary card-outline mb-4" id="remoteSyslog">
  <div class="card-header">
    <h3 class="card-title">
      <button type="button" class="btn btn-sm btn-outline-secondary me-2" id="toggleRemoteSyslog"
        data-bs-toggle="collapse" data-bs-target="#remoteSyslogBody" title="<cfif fwdOpen>Collapse<cfelse>Expand</cfif>">
        <i class="fas <cfif fwdOpen>fa-chevron-up<cfelse>fa-chevron-down</cfif>"></i>
      </button>
      <i class="fas fa-share-square"></i> Remote Syslog
      <cfif NOT fwdIsPro>
        <span class="badge bg-warning text-dark ms-2">Pro</span>
      <cfelseif fwdEnabled>
        <cfoutput><span class="badge bg-success ms-2">On: #EncodeForHTML(fwdHost)#:#EncodeForHTML(fwdPort)# (#UCase(fwdProtocol)#)</span></cfoutput>
      <cfelse>
        <span class="badge bg-secondary ms-2">Off</span>
      </cfif>
    </h3>
  </div>
  <div class="collapse<cfif fwdOpen> show</cfif>" id="remoteSyslogBody">
  <div class="card-body">
<cfif NOT fwdIsPro>
    <p class="mb-0">Forward every System Logs line to your SIEM or syslog server, over UDP, TCP or TLS.
      Remote Syslog is a Pro feature.</p>
<cfelse>
    <cfif StructKeyExists(session, "fwdMsg") AND Len(session.fwdMsg)>
      <cfoutput>
      <div class="alert alert-#session.fwdMsgType# alert-dismissible">
        <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
        #session.fwdMsg#
      </div>
      </cfoutput>
      <cfset StructDelete(session, "fwdMsg")>
    </cfif>

    <p>
      Sends every line that reaches System Logs to a remote syslog server or SIEM as it arrives.
      Tokens in web addresses (login, reset and share links)
      are hidden except for the last 4 characters, as on this page. If the server is
      unreachable, lines are queued (up to 500 MB) when the protocol is TCP or TLS, but not with UDP.
      <cfoutput>Each line is sent with the host name <strong>#EncodeForHTML(fwdServerName)#</strong>.</cfoutput>
    </p>

    <cfoutput>
    <form method="post" autocomplete="off">
      <input type="hidden" name="action" value="save_forward">
      <div class="form-check form-switch mb-3">
        <input class="form-check-input" type="checkbox" role="switch" id="fwdEnabled" name="fwd_enabled" value="1" <cfif fv.enabled>checked</cfif>>
        <label class="form-check-label" for="fwdEnabled"><strong>Forward to a remote syslog server</strong></label>
      </div>
      <div class="row">
        <div class="col-md-4 mb-3">
          <label class="form-label" for="fwdHost"><strong>Server</strong></label>
          <input type="text" class="form-control" id="fwdHost" name="fwd_host" maxlength="253"
            value="#EncodeForHTMLAttribute(fv.host)#" placeholder="siem.domain.tld or 192.0.2.10">
        </div>
        <div class="col-md-2 mb-3">
          <label class="form-label" for="fwdPort"><strong>Port</strong></label>
          <input type="number" class="form-control" id="fwdPort" name="fwd_port" min="1" max="65535"
            value="#EncodeForHTMLAttribute(fv.port)#">
        </div>
        <div class="col-md-2 mb-3">
          <label class="form-label" for="fwdProtocol"><strong>Protocol</strong></label>
          <select class="form-select" id="fwdProtocol" name="fwd_protocol">
            <option value="udp" <cfif fv.protocol EQ "udp">selected</cfif>>UDP</option>
            <option value="tcp" <cfif fv.protocol EQ "tcp">selected</cfif>>TCP</option>
            <option value="tls" <cfif fv.protocol EQ "tls">selected</cfif>>TLS</option>
          </select>
          <div class="form-text text-danger" id="fwdUdpNote" <cfif fv.protocol NEQ "udp">style="display:none"</cfif>>
            UDP does not queue: lines sent while the server is down are lost. Use TCP or TLS if it accepts them.
          </div>
        </div>
        <div class="col-md-4 mb-3">
          <label class="form-label" for="fwdFormat"><strong>Format</strong></label>
          <select class="form-select" id="fwdFormat" name="fwd_format">
            <option value="rfc5424" <cfif fv.format EQ "rfc5424">selected</cfif>>RFC 5424 (recommended)</option>
            <option value="rfc3164" <cfif fv.format EQ "rfc3164">selected</cfif>>RFC 3164 (BSD syslog)</option>
            <option value="json" <cfif fv.format EQ "json">selected</cfif>>JSON, one object per line</option>
          </select>
        </div>
      </div>

      <div id="fwdTlsBlock" <cfif fv.protocol NEQ "tls">style="display:none"</cfif>>
        <div class="row">
          <div class="col-md-8 mb-3">
            <label class="form-label" for="fwdCa"><strong>CA certificate</strong></label>
            <textarea class="form-control font-monospace" id="fwdCa" name="fwd_ca" rows="4"
              placeholder="Leave blank to keep the current certificate"></textarea>
            <div class="form-text">
              The certificate (PEM) of the CA that issued the server's certificate. Never a private key.
              Current: <cfif Len(fwdCaInfo)>#EncodeForHTML(fwdCaInfo)#<cfelse>none</cfif>
            </div>
            <cfif Len(fwdCaInfo)>
              <div class="form-check mt-1">
                <input class="form-check-input" type="checkbox" id="fwdCaRemove" name="fwd_ca_remove" value="1">
                <label class="form-check-label" for="fwdCaRemove">Remove the current certificate</label>
              </div>
            </cfif>
          </div>
          <div class="col-md-4 mb-3">
            <label class="form-label" for="fwdTlsCheck"><strong>Certificate check</strong></label>
            <select class="form-select" id="fwdTlsCheck" name="fwd_tls_check">
              <option value="name" <cfif fv.tls_check EQ "name">selected</cfif>>Must match the server name (recommended)</option>
              <option value="cert" <cfif fv.tls_check EQ "cert">selected</cfif>>Must be valid, any name</option>
            </select>
            <div class="form-text">With "match", the certificate must carry the name entered under Server.</div>
          </div>
        </div>
      </div>

      <button type="submit" class="btn btn-primary"
        onclick="this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Saving...';this.form.submit();">
        <i class="fas fa-save"></i> Save
      </button>
    </form>
    </cfoutput>

    <cfif fwdEnabled>
    <form method="post" class="mt-2">
      <input type="hidden" name="action" value="test_forward">
      <button type="submit" class="btn btn-outline-secondary"
        onclick="this.disabled=true;this.innerHTML='<i class=\'fas fa-spinner fa-spin\'></i> Sending...';this.form.submit();">
        <i class="fas fa-paper-plane"></i> Send test message
      </button>
    </form>
    </cfif>

    <script>
    document.getElementById('fwdProtocol').addEventListener('change', function() {
      var tls = this.value === 'tls';
      document.getElementById('fwdTlsBlock').style.display = tls ? '' : 'none';
      document.getElementById('fwdUdpNote').style.display = this.value === 'udp' ? '' : 'none';
      var port = document.getElementById('fwdPort');
      if (tls && port.value === '514') port.value = '6514';
      if (!tls && port.value === '6514') port.value = '514';
    });
    </script>
</cfif>
  </div>
  </div>
</div>
<script>
(function() {
  var body = document.getElementById('remoteSyslogBody'), btn = document.getElementById('toggleRemoteSyslog');
  body.addEventListener('shown.bs.collapse', function() { btn.querySelector('i').className = 'fas fa-chevron-up'; btn.title = 'Collapse'; });
  body.addEventListener('hidden.bs.collapse', function() { btn.querySelector('i').className = 'fas fa-chevron-down'; btn.title = 'Expand'; });
})();
</script>
