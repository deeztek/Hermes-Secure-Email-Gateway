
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
GENERATE LDAP ARGON2 PASSWORD
Requires: form.password to be set before including this template
Returns: ldapPassword variable containing the Argon2 hash

The password never reaches a command line: it goes to slappasswd through a
temporary owner-only file (-T), the same way AuthService.cfc does. Passed
with -s, Lucee split it on spaces (a password with a space was hashed
wrongly) and it showed in the process list. The output must be exactly an
Argon2 hash, because callers write it into an LDIF line.
--->

<cfset ldapPwFile = "/opt/hermes/tmp/" & LCase(BinaryEncode(BinaryDecode(GenerateSecretKey("AES", 128), "base64"), "hex")) & "_pw.txt">
<cftry>

<cfset FileWrite(ldapPwFile, "", "utf-8")>
<cfset FileSetAccessMode(ldapPwFile, "600")>
<cfset FileWrite(ldapPwFile, form.password, "utf-8")> <!--- cmdline-ok: password written to a mode 600 temp file, only its name reaches slappasswd -T --->

<cfexecute name="/usr/local/bin/docker"
    arguments="exec hermes_ldap slappasswd -o module-load=argon2.la -h {ARGON2} -T #ldapPwFile#"
    variable="ldapPassword"
    timeout="60">
</cfexecute>

<cftry><cfif FileExists(ldapPwFile)><cfset FileDelete(ldapPwFile)></cfif><cfcatch type="any"></cfcatch></cftry>

<!--- Trim any whitespace/newlines from the output --->
<cfset ldapPassword = TRIM(ldapPassword)>
<cfif REFind("^\{ARGON2\}\$argon2(id|i|d)\$v=[0-9]+\$m=[0-9]+,t=[0-9]+,p=[0-9]+\$[A-Za-z0-9+/]+\$[A-Za-z0-9+/]+$", ldapPassword) EQ 0>
    <cfthrow message="unexpected slappasswd output">
</cfif>

<cfcatch type="any">
    <cftry><cfif FileExists(ldapPwFile)><cfset FileDelete(ldapPwFile)></cfif><cfcatch type="any"></cfcatch></cftry>
    <cfset m="Generate LDAP Password: There was an error generating the LDAP Argon2 password">
    <cfinclude template="error.cfm">
    <cfabort>
</cfcatch>

</cftry>
