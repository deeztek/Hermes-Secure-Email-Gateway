<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
This file is part of Hermes Secure Email Gateway Pro Edition.
Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.
You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->
<!---
REMOTE SYSLOG ACTIONS (#435), included by view_system_logs.cfm for
action = save_forward | test_forward. Pro only, checked here and not just in
the page. Every field is validated server-side. Results go to
session.fwdMsg / session.fwdMsgType; the entered values are kept in
session.fwdForm when a save is refused. Ends with cflocation.
--->
<cfif NOT isDefined("session.edition") OR session.edition NEQ "Pro">
    <cfset session.fwdMsgType = "danger">
    <cfset session.fwdMsg = "Remote Syslog needs a Pro license.">
    <cflocation url="view_system_logs.cfm" addtoken="no">
</cfif>

<cfinclude template="get_syslog_forward_settings.cfm">

<cfif action is "save_forward">
    <cfset f = {
        enabled   = StructKeyExists(form, "fwd_enabled") AND form.fwd_enabled EQ "1",
        host      = StructKeyExists(form, "fwd_host") ? Trim(form.fwd_host) : "",
        port      = StructKeyExists(form, "fwd_port") ? Trim(form.fwd_port) : "",
        protocol  = StructKeyExists(form, "fwd_protocol") ? LCase(Trim(form.fwd_protocol)) : "",
        format    = StructKeyExists(form, "fwd_format") ? LCase(Trim(form.fwd_format)) : "",
        tls_check = StructKeyExists(form, "fwd_tls_check") ? LCase(Trim(form.fwd_tls_check)) : "",
        ca        = StructKeyExists(form, "fwd_ca") ? Trim(form.fwd_ca) : "",
        ca_remove = StructKeyExists(form, "fwd_ca_remove") AND form.fwd_ca_remove EQ "1"
    }>
    <cfset errors = []>
    <cfif Len(f.host) AND NOT fwdValidHost(f.host)>
        <cfset ArrayAppend(errors, "Server: enter a host name or an IP address (letters, digits, dots and hyphens).")>
    </cfif>
    <cfif f.enabled AND Len(f.host) EQ 0>
        <cfset ArrayAppend(errors, "Server: required to turn forwarding on.")>
    </cfif>
    <cfif NOT fwdValidPort(f.port)>
        <cfset ArrayAppend(errors, "Port: a number from 1 to 65535.")>
    </cfif>
    <cfif NOT ListFind(fwdProtocols, f.protocol)>
        <cfset ArrayAppend(errors, "Protocol: choose UDP, TCP or TLS.")>
    </cfif>
    <cfif NOT ListFind(fwdFormats, f.format)>
        <cfset ArrayAppend(errors, "Format: choose RFC 5424, RFC 3164 or JSON.")>
    </cfif>
    <cfif NOT ListFind(fwdTlsChecks, f.tls_check)>
        <cfset ArrayAppend(errors, "Certificate check: choose one of the options.")>
    </cfif>
    <!--- CA certificate: PEM certificates only, no keys, at most 64 KB --->
    <cfset newCa = "">
    <cfif Len(f.ca)>
        <cfif Len(f.ca) GT 65536>
            <cfset ArrayAppend(errors, "CA certificate: at most 64 KB.")>
        <cfelseif FindNoCase("PRIVATE KEY", f.ca)>
            <cfset ArrayAppend(errors, "CA certificate: this is a private key. Paste only the CA certificate; never paste a private key here.")>
        <cfelseif NOT Find("-----BEGIN CERTIFICATE-----", f.ca) OR REFind("[^\x09\x0A\x0D\x20-\x7E]", f.ca)>
            <cfset ArrayAppend(errors, "CA certificate: paste the certificate in PEM form (-----BEGIN CERTIFICATE----- ... -----END CERTIFICATE-----).")>
        <cfelse>
            <cftry>
                <cfset caCerts = fwdReadCerts(f.ca)>
                <!--- store the parsed certificates re-encoded, not the pasted text --->
                <cfset enc = CreateObject("java", "java.util.Base64").getMimeEncoder(64, CharsetDecode(Chr(10), "us-ascii"))>
                <cfloop array="#caCerts#" index="c">
                    <cfset newCa &= "-----BEGIN CERTIFICATE-----" & Chr(10) & enc.encodeToString(c.getEncoded()) & Chr(10) & "-----END CERTIFICATE-----" & Chr(10)>
                </cfloop>
                <cfcatch type="any">
                    <cfset ArrayAppend(errors, "CA certificate: not a valid certificate.")>
                </cfcatch>
            </cftry>
        </cfif>
    </cfif>
    <cfset caAfter = Len(newCa) OR (Len(fwdCaInfo) AND NOT f.ca_remove)>
    <cfif f.enabled AND f.protocol EQ "tls" AND NOT caAfter>
        <cfset ArrayAppend(errors, "TLS needs the CA certificate that issued the server's certificate.")>
    </cfif>

    <cfif ArrayLen(errors)>
        <cfset session.fwdMsgType = "danger">
        <cfset session.fwdMsg = ArrayToList(errors, "<br>")>
        <cfset f.ca = "">
        <cfset session.fwdForm = f>
        <cflocation url="view_system_logs.cfm##remoteSyslog" addtoken="no">
    </cfif>

    <cfset saveVals = {
        syslog_forward_enabled = f.enabled ? "1" : "0",
        syslog_forward_host = f.host,
        syslog_forward_port = Val(f.port),
        syslog_forward_protocol = f.protocol,
        syslog_forward_format = f.format,
        syslog_forward_tls_check = f.tls_check
    }>
    <cfloop collection="#saveVals#" item="k">
        <cfquery datasource="hermes">
        INSERT INTO system_settings (parameter, value)
        VALUES (<cfqueryparam value="#LCase(k)#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#saveVals[k]#" cfsqltype="cf_sql_varchar">)
        ON DUPLICATE KEY UPDATE value = VALUES(value)
        </cfquery>
    </cfloop>
    <cfif Len(newCa)>
        <cffile action="write" file="#fwdCaPath#" output="#newCa#" charset="us-ascii" addnewline="no">
    <cfelseif f.ca_remove AND FileExists(fwdCaPath)>
        <cffile action="delete" file="#fwdCaPath#">
    </cfif>

    <cfmodule template="syslog_forward_write.cfm">
    <cfif fwdWriteResult.ok>
        <cfset session.fwdMsgType = "success">
        <cfset session.fwdMsg = "Remote syslog settings saved." & (fwdWriteResult.changed ? " " & fwdWriteResult.message : "")>
    <cfelse>
        <cfset session.fwdMsgType = "danger">
        <cfset session.fwdMsg = "Settings saved, but " & EncodeForHTML(fwdWriteResult.message)>
    </cfif>
    <cflocation url="view_system_logs.cfm##remoteSyslog" addtoken="no">
</cfif>

<cfif action is "test_forward">
    <cfif NOT fwdEnabled>
        <cfset session.fwdMsgType = "warning">
        <cfset session.fwdMsg = "Turn forwarding on and save before sending a test message.">
        <cflocation url="view_system_logs.cfm##remoteSyslog" addtoken="no">
    </cfif>
    <!--- Fixed text only; nothing from the request reaches the command --->
    <cfexecute name="/usr/local/bin/docker"
        arguments="exec hermes_syslog /usr/bin/logger -d -n 127.0.0.1 -P 514 -t hermes-test 'Hermes SEG test message for remote syslog'"
        timeout="15" variable="fwdTestOut" />
    <!--- Give TCP/TLS a moment to connect, then look for errors from the forward action --->
    <cfexecute name="/bin/bash"
        arguments="-c 'sleep 4; /usr/local/bin/docker logs --since 10s hermes_syslog 2>&1 | grep -i -e remote_syslog -e omfwd -e gtls -e netstream | grep -iv resumed | tail -n 3'"
        timeout="30" variable="fwdTestLog" />
    <cfset sentTo = EncodeForHTML(fwdHost & ":" & fwdPort & " (" & UCase(fwdProtocol) & ")")>
    <cfif Len(Trim(fwdTestLog))>
        <cfset session.fwdMsgType = "danger">
        <cfset session.fwdMsg = "Test message sent to " & sentTo & ", but hermes_syslog reported a problem:<br><code>"
            & Replace(EncodeForHTML(Left(Trim(fwdTestLog), 900)), Chr(10), "<br>", "all") & "</code>">
    <cfelse>
        <cfset session.fwdMsgType = "success">
        <cfset session.fwdMsg = "Test message sent to " & sentTo & ". Look for ""Hermes SEG test message for remote syslog"" from host "
            & EncodeForHTML(fwdServerName) & " in your SIEM."
            & (fwdProtocol EQ "udp" ? " UDP gives no delivery confirmation, so a missing message there means the server or a firewall dropped it." : "")>
    </cfif>
    <cflocation url="view_system_logs.cfm##remoteSyslog" addtoken="no">
</cfif>
