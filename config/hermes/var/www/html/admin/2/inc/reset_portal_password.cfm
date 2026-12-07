<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2025. All Rights Reserved.

Resets the Secure Email Portal password for an external recipient.
Two-step process: encode password via CLITool, then set the encoded password.
Expects: portal_email, portal_pass1 (validated before including)
--->

<!--- Both values go into generated shell scripts: checked again here, and
     single-quoted for the shell. --->
<cfif REFind("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z0-9-]{2,}$", portal_email) EQ 0 OR REFind("[\x00-\x1F\x7F]", portal_pass1) GT 0>
  <cfthrow message="Reset portal password: invalid e-mail address or password">
</cfif>
<cfinclude template="generate_customtrans.cfm">

<!--- Step 1: Encode the password via CLITool --->
<cfset encodedPasswordFile = "/opt/hermes/tmp/#customtrans3#_portal_password">
<cfset scriptContent = "##!/bin/bash" & chr(10) & "docker exec hermes_ciphermail /usr/bin/java -cp '/usr/share/djigzo/lib/*' mitm.application.djigzo.tools.CLITool --encode-password '" & Replace(portal_pass1, "'", "'\''", "ALL") & "' >> " & encodedPasswordFile & chr(10)>
<cfset scriptPath = "/opt/hermes/tmp/#customtrans3#_reset_portal_password1.sh">
<cffile action="write" file="#scriptPath#" output="#scriptContent#">
<cfexecute name="/bin/chmod" arguments="+x #scriptPath#" timeout="60"></cfexecute>
<cfexecute name="#scriptPath#" timeout="240" outputfile="/dev/null" arguments=""></cfexecute>
<cfif fileExists(scriptPath)>
  <cffile action="delete" file="#scriptPath#">
</cfif>

<!--- Read the encoded password --->
<cffile action="read" file="#encodedPasswordFile#" variable="encodedpassword">
<cfset encodedpassword = trim(encodedpassword)>
<cfif fileExists(encodedPasswordFile)>
  <cffile action="delete" file="#encodedPasswordFile#">
</cfif>

<!--- Step 2: Set the encoded portal password in Ciphermail --->
<cfset scriptContent = "##!/bin/bash" & chr(10) & "docker exec hermes_ciphermail /usr/bin/java -cp '/usr/share/djigzo/lib/*' mitm.application.djigzo.tools.CLITool --set-property user.portal.password --encrypt --email '" & portal_email & "' --value '" & Replace(encodedpassword, "'", "'\''", "ALL") & "'" & chr(10)>
<cfset scriptPath = "/opt/hermes/tmp/#customtrans3#_reset_portal_password2.sh">
<cffile action="write" file="#scriptPath#" output="#scriptContent#">
<cfexecute name="/bin/chmod" arguments="+x #scriptPath#" timeout="60"></cfexecute>
<cfexecute name="#scriptPath#" timeout="240" outputfile="/dev/null" arguments=""></cfexecute>
<cfif fileExists(scriptPath)>
  <cffile action="delete" file="#scriptPath#">
</cfif>
