
<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

MAIL ENCRYPTION KEYS
Puts the EC key pair for Dovecot mail-crypt (encryption at rest) in order.
The work is done by /opt/hermes/scripts/mail_crypt_keys.sh, which the upgrade
also uses. The pair lives in /opt/hermes/keys/ (on the Docker host:
config/hermes/opt/hermes/keys/ in the install folder) and is mounted into the
Dovecot container at /keys/. (#413)

An existing private key is never replaced by a different one: mail encrypted
with it would become unreadable.

Input:  keyMode  "generate" (make a pair if there is none) or "repair"
        keyCurve one of prime256v1, secp384r1, secp521r1 (checked by the
                 caller and again by the script)
Output: keyGenResult "success" or "error"; keyGenError has the reason

Called from: email_server_settings_action.cfm
--->

<cfparam name="keyCurve" default="prime256v1">
<cfparam name="keyMode" default="repair">

<cfset keyGenResult = "error">
<cfset keyGenError = "The key script did not finish.">
<cftry>
    <!--- exit 0 and 2>&1: Lucee throws on a non-zero exit with stderr output,
         which would hide the reason the script prints --->
    <cfset keyCmd = '/bin/bash /opt/hermes/scripts/mail_crypt_keys.sh "$1" /opt/hermes/keys "$2" 2>&1; exit 0'>
    <cfexecute name="/bin/sh"
        arguments="#['-c', keyCmd, 'mail_crypt_keys', keyMode, keyCurve]#"
        variable="keyOut" timeout="30" />
    <cfif REFind("RESULT=(generated|repaired|ok|none)", keyOut) GT 0>
        <cfset keyGenResult = "success">
        <cfset keyGenError = "">
    <cfelseif Find("RESULT=error", keyOut) GT 0>
        <cfset keyGenError = Trim(Replace(keyOut, "RESULT=error", ""))>
    </cfif>
<cfcatch type="any">
    <cfset keyGenError = cfcatch.message>
</cfcatch>
</cftry>
