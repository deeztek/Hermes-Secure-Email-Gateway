<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
Remote syslog forwarding settings (#435), for the System Logs page, the
forward.conf writer and the Pro heal/teardown. Sets:
    fwdEnabled      true when forwarding is switched on
    fwdHost         remote syslog server (host name or IP address)
    fwdPort         1-65535
    fwdProtocol     udp | tcp | tls
    fwdFormat       rfc5424 | rfc3164 | json
    fwdTlsCheck     name (certificate must match the host) | cert (valid only)
    fwdServerName   this server's name, sent as the host of every line
    fwdConfPath     forward.conf as the console sees it
    fwdCaPath       the CA certificate for TLS, as the console sees it
    fwdCaInfo       "" or a one-line description of the stored CA certificate
and the validators fwdValidHost(), fwdValidPort(), fwdReadCerts().
A stored value that fails validation falls back to its default, so the writer
never builds a config from a bad value.
--->
<cfset fwdConfPath = "/etc/hermes-syslog/forward.conf">
<cfset fwdCaPath = "/etc/hermes-syslog/forward-ca.pem">
<cfset fwdProtocols = "udp,tcp,tls">
<cfset fwdFormats = "rfc5424,rfc3164,json">
<cfset fwdTlsChecks = "name,cert">

<!--- Host name (labels of letters, digits, hyphens), IPv4 or IPv6 --->
<cfset fwdValidHost = function(h) {
    if (Len(h) EQ 0 OR Len(h) GT 253) return false;
    if (REFind("^[0-9]{1,3}(\.[0-9]{1,3}){3}$", h)) {
        for (var o in ListToArray(h, ".")) { if (Val(o) GT 255) return false; }
        return true;
    }
    if (Find(":", h)) return REFind("^[0-9A-Fa-f:.]{2,45}$", h) GT 0 AND ListLen(h, ":") GTE 2;
    return REFind("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$", h) GT 0;
}>
<cfset fwdValidPort = function(p) {
    return REFind("^[0-9]{1,5}$", p) AND Val(p) GTE 1 AND Val(p) LTE 65535;
}>
<!--- PEM text to an array of X509Certificate; throws on anything else --->
<cfset fwdReadCerts = function(pem) {
    var cf = CreateObject("java", "java.security.cert.CertificateFactory").getInstance("X.509");
    var bytes = CharsetDecode(pem, "us-ascii");
    var list = cf.generateCertificates(CreateObject("java", "java.io.ByteArrayInputStream").init(bytes));
    var out = [];
    var it = list.iterator();
    while (it.hasNext()) ArrayAppend(out, it.next());
    if (ArrayLen(out) EQ 0) throw(message="No certificate found");
    return out;
}>

<cfquery name="getFwdSettings" datasource="hermes">
SELECT parameter, value FROM system_settings WHERE parameter LIKE 'syslog\_forward\_%'
</cfquery>
<cfset fwdStored = {}>
<cfloop query="getFwdSettings">
    <cfset fwdStored[getFwdSettings.parameter] = Trim(getFwdSettings.value)>
</cfloop>
<cfset fwdGet = function(k, d) { return StructKeyExists(fwdStored, "syslog_forward_" & k) ? fwdStored["syslog_forward_" & k] : d; }>

<cfset fwdHost = fwdGet("host", "")>
<cfif NOT fwdValidHost(fwdHost)><cfset fwdHost = ""></cfif>
<cfset fwdPort = fwdGet("port", "514")>
<cfif NOT fwdValidPort(fwdPort)><cfset fwdPort = "514"></cfif>
<cfset fwdProtocol = LCase(fwdGet("protocol", "tcp"))>
<cfif NOT ListFind(fwdProtocols, fwdProtocol)><cfset fwdProtocol = "tcp"></cfif>
<cfset fwdFormat = LCase(fwdGet("format", "rfc5424"))>
<cfif NOT ListFind(fwdFormats, fwdFormat)><cfset fwdFormat = "rfc5424"></cfif>
<cfset fwdTlsCheck = LCase(fwdGet("tls_check", "name"))>
<cfif NOT ListFind(fwdTlsChecks, fwdTlsCheck)><cfset fwdTlsCheck = "name"></cfif>
<!--- On only with a usable host --->
<cfset fwdEnabled = fwdGet("enabled", "0") EQ "1" AND Len(fwdHost) GT 0>

<!--- This server's name: Postfix myhostname (parameters: child=1 holds the value) --->
<cfquery name="getFwdServerName" datasource="hermes">
SELECT parameter AS value FROM parameters
WHERE parent_name = 'myhostname' AND child = '1' AND module = 'postfix' AND conf_file = 'main.cf'
LIMIT 1
</cfquery>
<cfset fwdServerName = Trim(getFwdServerName.value)>
<cfif NOT fwdValidHost(fwdServerName)><cfset fwdServerName = "hermes"></cfif>

<cfset fwdCaInfo = "">
<cfif FileExists(fwdCaPath)>
    <cftry>
        <cfset fwdCaCerts = fwdReadCerts(FileRead(fwdCaPath, "us-ascii"))>
        <cfset fwdCaInfo = fwdCaCerts[1].getSubjectX500Principal().getName()
            & ", valid until " & DateFormat(fwdCaCerts[1].getNotAfter(), "yyyy-mm-dd")
            & (ArrayLen(fwdCaCerts) GT 1 ? " (+" & (ArrayLen(fwdCaCerts) - 1) & " more)" : "")>
        <cfcatch type="any"><cfset fwdCaInfo = ""></cfcatch>
    </cftry>
</cfif>
