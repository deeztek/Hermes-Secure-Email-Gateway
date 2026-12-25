<!---
SETUP DEVICES - OUTLOOK ACTION (#417; Mac added in v261214)

Creates the app password for this computer and, for Windows, reads the
user's calendars and address books from Nextcloud, then sends the browser to
the result page: device=outlook-result (Windows) or outlook-mac-result (Mac,
form.platform=mac). The Mac result page needs no collection list: macOS
Calendar and Contacts find every calendar and address book themselves.

App password: the same three steps as My App Passwords
(inc/app_password_actions.cfm "create") and the Apple wizard
(admin/2/inc/generate_mobile_setup_token.cfm): Nextcloud token, doveadm
ARGON2ID hash for Dovecot, row in app_passwords. One password works for
IMAP, SMTP, CalDAV and CardDAV.

The plaintext goes into the session for one display only; the result page
clears it on first render, so it never appears in a URL or in history.

Collections: `dav_import.php list <user>` inside hermes_nextcloud (read
only). If listing fails the wizard still works: CalDAV Synchronizer's
"Test or discover settings" shows the same list.
--->

<cfparam name="form.label" default="">
<cfparam name="form.platform" default="windows">

<!--- Allowlist: only these two values pick the pages to return to. --->
<cfset isMac = (form.platform EQ "mac")>
<cfset backUrl = isMac ? "setup_devices.cfm?device=outlook-mac" : "setup_devices.cfm?device=outlook">

<cfset thisUsername = session.email>
<cfset labelTrim = Trim(form.label)>

<!--- SECURITY: same allowlist as My App Passwords; nextcloud_app_password.cfm
     writes the label into a shell script. --->
<cfif labelTrim EQ "" OR Len(labelTrim) GT 100 OR REFind("^[A-Za-z0-9 ._()@+-]{1,100}$", labelTrim) EQ 0>
    <cfset session.setupDevicesError = "The computer name may use letters, digits, spaces and . _ ( ) @ + - (up to 100 characters).">
    <cfset session.m = 60>
    <cflocation url="#backUrl#" addtoken="no">
</cfif>
<cfif REFind("^[^@\s""'`$\\;|&<>]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$", thisUsername) EQ 0>
    <cfset session.setupDevicesError = "Your account name could not be read. Sign out and in again, then retry.">
    <cfset session.m = 60>
    <cflocation url="#backUrl#" addtoken="no">
</cfif>

<!--- 1. Nextcloud token --->
<cfset ncAppPasswordAction = "create">
<cfset ncAppPasswordUser   = thisUsername>
<cfset ncAppPasswordName   = labelTrim>
<cfinclude template="../../../admin/2/inc/nextcloud_app_password.cfm">
<cfif ncAppPasswordResult NEQ "success" OR Len(ncAppPassword) EQ 0>
    <cfset session.setupDevicesError = "Could not create the app password in Nextcloud. Try again, or ask your administrator to check that Nextcloud is on for your mailbox.">
    <cfset session.m = 60>
    <cflocation url="#backUrl#" addtoken="no">
</cfif>
<cfset newPlain = ncAppPassword>
<cfset newNcTokenId = ncAppPasswordTokenId>

<!--- A failure after this point must not leave a working Nextcloud token
     that My App Passwords does not list (the user could not revoke it).
     Deletes this one token by id (the helper's delete mode goes by label and
     would also remove an older token with the same name). The user name and
     id are positional parameters, never spliced into the command. --->
<cfset dropNewNcToken = function() {
    if (NOT REFind("^[0-9]+$", newNcTokenId)) { return; }
    try {
        cfexecute(name="/bin/sh", timeout="30", variable="dropOut",
            arguments=["-c", "exec /usr/local/bin/docker exec -u www-data hermes_nextcloud php /var/www/html/occ user:auth-tokens:delete ""$1"" ""$2"" 2>&1", "sh", thisUsername, newNcTokenId]);
    } catch (any e) {
        cflog(file="hermes", type="warning", text="setup_outlook_action: could not delete Nextcloud token " & newNcTokenId & ": " & e.message);
    }
}>

<!--- 2. Hash for Dovecot (IMAP/SMTP) --->
<cftry>
    <cfexecute name="/usr/local/bin/docker"
        arguments="exec hermes_dovecot doveadm pw -s ARGON2ID -p #newPlain#"
        variable="passwordHash"
        timeout="60">
    </cfexecute>
    <cfset passwordHash = Trim(passwordHash)>
    <cfif passwordHash EQ "" OR NOT FindNoCase("{ARGON2ID}", passwordHash)>
        <cfthrow message="doveadm pw returned unexpected output">
    </cfif>
<cfcatch type="any">
    <cfset dropNewNcToken()>
    <cfset session.setupDevicesError = "Could not finish creating the app password (mail side). Try again.">
    <cfset session.m = 60>
    <cflocation url="#backUrl#" addtoken="no">
</cfcatch>
</cftry>

<!--- 3. Save --->
<cftry>
    <cfquery datasource="hermes">
        INSERT INTO app_passwords (username, label, password, nc_token_id)
        VALUES (
            <cfqueryparam value="#thisUsername#" cfsqltype="cf_sql_varchar">,
            <cfqueryparam value="#labelTrim#" cfsqltype="cf_sql_varchar">,
            <cfqueryparam value="#passwordHash#" cfsqltype="cf_sql_varchar">,
            <cfqueryparam value="#newNcTokenId#" cfsqltype="cf_sql_varchar" null="#(newNcTokenId EQ '')#">
        )
    </cfquery>
<cfcatch type="any">
    <cfset dropNewNcToken()>
    <cfset session.setupDevicesError = "Could not save the app password. Try again.">
    <cfset session.m = 60>
    <cflocation url="#backUrl#" addtoken="no">
</cfcatch>
</cftry>

<!--- 4. Calendars and address books. The user name is passed as a
     positional parameter ("$1"), never spliced into the command; stderr is
     folded into stdout because Lucee's cfexecute throws on stderr. --->
<cfset collections = {"calendars": [], "addressbooks": []}>
<cfset listOk = false>
<cfif isMac>
    <cfset session.outlookMacSetup = {"plain": newPlain, "label": labelTrim}>
    <cflocation url="setup_devices.cfm?device=outlook-mac-result" addtoken="no">
</cfif>
<cftry>
    <cfset listArgs = ["-c", "exec /usr/local/bin/docker exec -u www-data hermes_nextcloud php /opt/hermes/scripts/dav_import.php list ""$1"" 2>&1", "sh", thisUsername]>
    <cfexecute name="/bin/sh"
        arguments="#listArgs#"
        variable="listOut"
        timeout="60">
    </cfexecute>
    <cfset jsonLine = REMatch("\{""calendars"".*\}", listOut)>
    <cfif ArrayLen(jsonLine) GT 0 AND IsJSON(jsonLine[1])>
        <cfset collections = DeserializeJSON(jsonLine[1])>
        <cfset listOk = true>
    <cfelse>
        <cflog file="hermes" type="warning" text="setup_outlook_action: collection list failed: #Left(REReplace(listOut, '[\r\n]+', ' ', 'all'), 300)#">
    </cfif>
<cfcatch type="any">
    <cflog file="hermes" type="warning" text="setup_outlook_action: collection list failed: #cfcatch.message#">
</cfcatch>
</cftry>

<cfset session.outlookSetup = {
    "plain": newPlain,
    "label": labelTrim,
    "listOk": listOk,
    "collections": collections
}>
<cflocation url="setup_devices.cfm?device=outlook-result" addtoken="no">
