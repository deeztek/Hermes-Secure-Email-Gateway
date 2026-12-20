<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
This file is part of Hermes Secure Email Gateway Pro Edition.
Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.
You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->
<!---
REMOTE SYSLOG WRITER (#435). Builds config/syslog/forward.conf from the
syslog_forward_* settings, lets hermes_syslog validate it, and restarts
hermes_syslog when it changed. A config that fails validation is not kept: the
previous file is put back and hermes_syslog keeps running as it was.

Call with <cfmodule template="syslog_forward_write.cfm">. Optional attribute
off="true" writes the switched-off file whatever the settings say (Pro
teardown). Sets caller.fwdWriteResult = {ok, changed, message}. Never throws.

forward.conf is included inside the "store" ruleset of rsyslog.conf, after
the masking filter, so the forwarded lines are the masked ones. The formats
are templates in rsyslog.conf (templates cannot be defined inside a ruleset).
--->
<cfif thisTag.executionMode NEQ "start"><cfexit method="exittag"></cfif>
<cfparam name="attributes.off" default="false">
<cfset res = {ok = false, changed = false, message = ""}>
<cftry>
    <cfinclude template="get_syslog_forward_settings.cfm">
    <cfset nl = Chr(10)>
    <cfset conf = "## Written by the Hermes console (System > System Logs > Remote Syslog)." & nl
                & "## Do not edit: the next save replaces it." & nl>
    <cfif fwdEnabled AND NOT attributes.off AND (fwdProtocol NEQ "tls" OR Len(fwdCaInfo))>
        <!--- Every value below passed the validators in get_syslog_forward_settings.cfm:
             host and server name are letters, digits, dots, hyphens and colons only --->
        <cfset conf &= 'set $.hermes_host = "' & fwdServerName & '";' & nl
                     & 'set $.hermes_msg = ltrim($msg);' & nl
                     & 'action(type="omfwd" name="remote_syslog" target="' & fwdHost & '" port="' & fwdPort & '"' & nl
                     & '       protocol="' & (fwdProtocol EQ "udp" ? "udp" : "tcp") & '" template="hermes_fwd_' & fwdFormat & '"' & nl>
        <cfif fwdProtocol EQ "tls">
            <cfset conf &= '       StreamDriver="gtls" StreamDriverMode="1"' & nl
                         & '       StreamDriverAuthMode="' & (fwdTlsCheck EQ "name" ? "x509/name" : "x509/certvalid") & '"' & nl
                         & (fwdTlsCheck EQ "name" ? '       StreamDriverPermittedPeers="' & fwdHost & '"' & nl : "")
                         & '       streamDriver.CAFile="/etc/rsyslog-hermes/forward-ca.pem"' & nl>
        </cfif>
        <cfset conf &= '       queue.type="LinkedList" queue.filename="remote_syslog" queue.maxDiskSpace="500m"' & nl
                     & '       queue.saveOnShutdown="on" action.resumeRetryCount="-1" action.resumeInterval="30")' & nl>
    <cfelse>
        <cfset conf &= "## Remote syslog forwarding is off." & nl>
    </cfif>

    <cfset previous = FileExists(fwdConfPath) ? FileRead(fwdConfPath, "utf-8") : "">
    <cfif previous EQ conf>
        <cfset res.ok = true>
        <cfset res.message = "No change.">
    <cfelse>
        <cffile action="write" file="#fwdConfPath#" output="#conf#" charset="utf-8" addnewline="no">
        <cfexecute name="/usr/local/bin/docker"
            arguments="exec hermes_syslog /bin/bash -c 'rsyslogd -N1 -f /etc/rsyslog-hermes/rsyslog.conf 2>&1; echo rc=$?'"
            timeout="30" variable="fwdCheck" />
        <cfif NOT REFind("rc=0\s*$", fwdCheck)>
            <cfif Len(previous)>
                <cffile action="write" file="#fwdConfPath#" output="#previous#" charset="utf-8" addnewline="no">
            <cfelse>
                <cffile action="delete" file="#fwdConfPath#">
            </cfif>
            <!--- last error line from rsyslog, without the trailing rc= --->
            <cfset fwdLines = ListToArray(REReplace(fwdCheck, "rc=[0-9]+\s*$", ""), Chr(10))>
            <cfset res.message = "the remote syslog settings were not applied: hermes_syslog rejected the configuration"
                & (ArrayLen(fwdLines) ? " (" & Left(Trim(fwdLines[ArrayLen(fwdLines)]), 300) & ")" : "") & ".">
        <cfelse>
            <cfexecute name="/usr/local/bin/docker" arguments="restart hermes_syslog" timeout="60" variable="fwdRestart" />
            <cfset res.ok = true>
            <cfset res.changed = true>
            <cfset res.message = "hermes_syslog restarted.">
        </cfif>
    </cfif>
    <cfcatch type="any">
        <cfset res.ok = false>
        <cfset res.message = "the remote syslog settings could not be applied: " & cfcatch.message>
    </cfcatch>
</cftry>
<cfset caller.fwdWriteResult = res>
