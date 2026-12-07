<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2025. All Rights Reserved.

Resets the static PDF encryption password for an external recipient.
Expects: pdf_email, pdf_pass1 (validated before including)
--->

<!--- Set password in Ciphermail via CLITool --->
<!--- Both values go into a generated shell script: checked again here, and
     single-quoted for the shell. --->
<cfif REFind("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z0-9-]{2,}$", pdf_email) EQ 0 OR REFind("[\x00-\x1F\x7F]", pdf_pass1) GT 0>
  <cfthrow message="Reset PDF password: invalid e-mail address or password">
</cfif>
<cfinclude template="generate_customtrans.cfm">

<cfset scriptContent = "##!/bin/bash" & chr(10) & "docker exec hermes_ciphermail /usr/bin/java -cp '/usr/share/djigzo/lib/*' mitm.application.djigzo.tools.CLITool --set-property user.password --value '" & Replace(pdf_pass1, "'", "'\''", "ALL") & "' --encrypt --email '" & pdf_email & "'" & chr(10)>
<cfset scriptPath = "/opt/hermes/tmp/#customtrans3#_reset_pdf_password.sh">
<cffile action="write" file="#scriptPath#" output="#scriptContent#">
<cfexecute name="/bin/chmod" arguments="+x #scriptPath#" timeout="60"></cfexecute>
<cfexecute name="#scriptPath#" timeout="240" outputfile="/dev/null" arguments=""></cfexecute>
<cfif fileExists(scriptPath)>
  <cffile action="delete" file="#scriptPath#">
</cfif>

<!--- Update encrypted password in hermes DB --->
<cffile action="read" file="/opt/hermes/keys/hermes.key" variable="hermeskey">
<cfset encrypted_pdf_password = encrypt(pdf_pass1, hermeskey, "AES", "Base64")>
<cfquery datasource="hermes">
  UPDATE external_recipients
  SET pdf_password = <cfqueryparam value="#encrypted_pdf_password#" cfsqltype="cf_sql_varchar">
  WHERE email = <cfqueryparam value="#pdf_email#" cfsqltype="cf_sql_varchar">
</cfquery>
