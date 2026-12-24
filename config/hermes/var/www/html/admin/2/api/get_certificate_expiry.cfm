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

<!--- AJAX endpoint for the dashboard Certificates card (#439) - returns JSON.

     Every certificate on System Certificates with the days left before it
     expires and what it is bound to (Console, SMTP, Webmail, a mailbox
     domain). The file paths are the ones view_system_certificates.cfm uses.
     The end date is read with Java's X.509 parser from the first
     CERTIFICATE block of the file, so no shell command runs and any private
     key in the same file is never parsed. A file Java cannot read (another
     PEM label, DER, an encoding Java rejects) falls back to openssl, which is
     how System Certificates reads it, so the card and that page agree. --->

<cfcontent type="application/json">
<cfheader name="Cache-Control" value="no-cache, no-store, must-revalidate">

<cftry>

<cfquery name="getCerts" datasource="hermes">
    SELECT id, type, friendly_name, domain_name, file_name FROM system_certificates
</cfquery>
<cfquery name="getBindings" datasource="hermes">
    SELECT parameter, value2 FROM parameters2
    WHERE (parameter = 'console.certificate' AND module = 'console')
       OR (parameter IN ('smtp.certificate', 'mail.certificate') AND module = 'certificates')
</cfquery>
<cfquery name="getMailboxCerts" datasource="hermes">
    SELECT DISTINCT mailbox_certificate FROM mailbox_domains WHERE mailbox_certificate IS NOT NULL
</cfquery>

<cfset bound = {}>
<cfloop query="getBindings">
    <cfset label = {"console.certificate": "Console", "smtp.certificate": "SMTP", "mail.certificate": "Webmail"}[getBindings.parameter]>
    <cfset key = Trim(getBindings.value2)>
    <cfif key NEQ "">
        <cfif NOT StructKeyExists(bound, key)><cfset bound[key] = []></cfif>
        <cfset ArrayAppend(bound[key], label)>
    </cfif>
</cfloop>
<cfloop query="getMailboxCerts">
    <cfset key = Trim(getMailboxCerts.mailbox_certificate)>
    <cfif key NEQ "">
        <cfif NOT StructKeyExists(bound, key)><cfset bound[key] = []></cfif>
        <cfset ArrayAppend(bound[key], "Mailbox domain")>
    </cfif>
</cfloop>

<cfset nowMs = CreateObject("java", "java.lang.System").currentTimeMillis()>
<cfset certFactory = CreateObject("java", "java.security.cert.CertificateFactory").getInstance("X.509")>
<cfset certs = []>

<cfloop query="getCerts">
    <cfset item = {
        "name": getCerts.friendly_name,
        "domain": getCerts.domain_name,
        "type": getCerts.type,
        "usedFor": StructKeyExists(bound, getCerts.id) ? bound[getCerts.id] : [],
        "state": "na",
        "daysLeft": "",
        "expires": ""
    }>
    <cfif getCerts.type EQ "Imported">
        <cfset path = "/opt/hermes/ssl/#getCerts.file_name#_hermes.pem">
    <cfelseif getCerts.type EQ "Acme">
        <cfset path = "/etc/letsencrypt/live/#getCerts.file_name#/fullchain.pem">
    <cfelse>
        <cfset path = "">
    </cfif>
    <!--- file_name comes from the certificate pages; refuse anything that
         could leave the directory. --->
    <cfif path NEQ "" AND REFind("[/\\]|\.\.", getCerts.file_name)>
        <cfset path = "">
        <cfset item.state = "error">
    </cfif>

    <cfif path NEQ "" AND NOT FileExists(path)>
        <cfset item.state = "pending">
    <cfelseif path NEQ "">
        <cfset notAfter = "">
        <cftry>
            <cfset pem = FileRead(path, "utf-8")>
            <cfset block = REMatch("-----BEGIN CERTIFICATE-----[A-Za-z0-9+/=\s]+-----END CERTIFICATE-----", pem)>
            <cfif ArrayLen(block) EQ 0>
                <cfthrow message="no certificate block">
            </cfif>
            <cfset b64 = REReplace(block[1], "-----(BEGIN|END) CERTIFICATE-----|\s", "", "all")>
            <cfset stream = CreateObject("java", "java.io.ByteArrayInputStream").init(BinaryDecode(b64, "base64"))>
            <cfset notAfter = certFactory.generateCertificate(stream).getNotAfter()>
            <cfcatch type="any">
                <cfset notAfter = "">
            </cfcatch>
        </cftry>

        <!--- Fallback: openssl prints "notAfter=Mar  1 12:00:00 2027 GMT".
             Arguments go as an array, so no shell parses the path. --->
        <cfif NOT IsDate(notAfter)>
            <cftry>
                <cfset opensslOut = "">
                <cfexecute name="/usr/bin/openssl"
                    arguments="#['x509', '-in', path, '-noout', '-enddate']#"
                    variable="opensslOut"
                    timeout="15">
                </cfexecute>
                <cfset endText = REReplace(Trim(ListRest(Trim(opensslOut), "=")), "\s+", " ", "all")>
                <cfset fmt = CreateObject("java", "java.text.SimpleDateFormat").init("MMM d HH:mm:ss yyyy z", CreateObject("java", "java.util.Locale").US)>
                <cfset notAfter = fmt.parse(endText)>
                <cfcatch type="any">
                    <cfset notAfter = "">
                </cfcatch>
            </cftry>
        </cfif>

        <cfif IsDate(notAfter)>
            <cfset notAfterMs = notAfter.getTime()>
            <cfset item.expires = DateTimeFormat(notAfter, "yyyy-mm-dd HH:nn")>
            <cfset item.daysLeft = Int((notAfterMs - nowMs) / 86400000)>
            <cfif notAfterMs LTE nowMs>
                <cfset item.state = "expired">
            <cfelseif item.daysLeft LT 7>
                <cfset item.state = "danger">
            <cfelseif item.daysLeft LT 14>
                <cfset item.state = "warning">
            <cfelse>
                <cfset item.state = "ok">
            </cfif>
        <cfelse>
            <cfset item.state = "error">
        </cfif>
    </cfif>
    <cfset ArrayAppend(certs, item)>
</cfloop>

<!--- Soonest first; certificates without a date go last. --->
<cfset ArraySort(certs, function(a, b) {
    var da = IsNumeric(a.daysLeft) ? a.daysLeft : 999999;
    var db = IsNumeric(b.daysLeft) ? b.daysLeft : 999999;
    return da - db;
})>

<cfset response = {"success": true, "certificates": certs}>

<cfcatch type="any">
    <cflog file="hermes" type="error" text="get_certificate_expiry.cfm: #cfcatch.message# #cfcatch.detail#">
    <cfset response = {
        "success": false,
        "error": "Certificate details are temporarily unavailable."
    }>
</cfcatch>

</cftry>

<cfoutput>#serializeJSON(response)#</cfoutput>
