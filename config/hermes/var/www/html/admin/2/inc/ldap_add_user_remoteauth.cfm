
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
ADD REMOTE AUTH USER TO LDAP
Requires the following variables to be set before including:
- ldapUsername: The username (cn and uid)
- ldapFirstName: User's first name (givenName)
- ldapLastName: User's last name (sn)
- ldapEmail: User's email address (mail)
- ldapRemoteauthDomain: The remoteauth domain for seeAlso/associatedDomain

This creates an LDAP user WITHOUT a password - authentication is handled by the remote server
via the remoteauth overlay. The seeAlso attribute points to the remote DN.
--->

<!--- GENERATE CUSTOMTRANS FOR UNIQUE TEMP FILENAMES --->
<cfinclude template="generate_customtrans.cfm">

<!--- INITIALIZE ERROR VARIABLES --->
<cfset ldapAddResult = "">
<cfset ldapAddError = "">

<!--- GET THE REMOTE DN PATTERN FOR THIS DOMAIN --->
<cfquery name="getRemoteMapping" datasource="hermes">
    SELECT server_address, remote_dn_pattern FROM remoteauth_mappings WHERE domain_name = <cfqueryparam value="#ldapRemoteauthDomain#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- BUILD THE SEEALSO DN - This points to the remote user DN.
     Placeholder semantics (must match the admin-facing help in view_remoteauth.cfm
     and add_mailbox.cfm):
       {username}  = local part of email (e.g. jsmith) — for sAMAccountName / uid patterns
       {email}     = full email address (e.g. jsmith@example.com)
       {firstname} = First Name field
       {lastname}  = Last Name field --->
<!--- Auto-provisioning (#332) read these users out of the directory itself, so
     it knows each one's REAL DN and passes it in dirSourceDnByEmail. Use that
     in preference to rebuilding one from the pattern.

     This matters because {username} is only ever the email local part. Where a
     directory's account name differs from it, jdoe versus john.doe, a
     reconstructed DN points at nothing and the user cannot sign in. The
     enumerated DN cannot be wrong: the directory returned it. --->
<!--- Names come from forms and from the database (including rows saved
     before unsafe_text_chars.cfm existed); strip what this file cannot hold.
     Done before the seeAlso DN is built, because the names go into it. --->
<cfinclude template="unsafe_text_chars.cfm">
<cfif IsDefined("ldapFirstName")><cfset ldapFirstName = REReplace(ldapFirstName, unsafeTextRegex, "", "ALL")></cfif>
<cfif IsDefined("ldapLastName")><cfset ldapLastName = REReplace(ldapLastName, unsafeTextRegex, "", "ALL")></cfif>
<cfif IsDefined("ldapDisplayName")><cfset ldapDisplayName = REReplace(ldapDisplayName, unsafeTextRegex, "", "ALL")></cfif>

<cfset ldapSeeAlso = "">
<cfif isDefined("dirSourceDnByEmail") AND IsStruct(dirSourceDnByEmail)
      AND StructKeyExists(dirSourceDnByEmail, LCase(ldapEmail))
      AND Len(Trim(dirSourceDnByEmail[LCase(ldapEmail)]))>
    <cfset ldapSeeAlso = Trim(dirSourceDnByEmail[LCase(ldapEmail)])>
</cfif>

<cfif NOT Len(ldapSeeAlso)>
<cfset ldapSeeAlso = getRemoteMapping.remote_dn_pattern>
<!--- ListFirst on `@` handles both shapes:
       mailbox/relay users: ldapUsername = "jsmith@company.com" -> "jsmith"
       system users:        ldapUsername = "hermesadmin"        -> "hermesadmin" --->
<cfset ldapSeeAlso = ReplaceNoCase(ldapSeeAlso, "{username}", ListFirst(ldapUsername, "@"), "ALL")>
<cfset ldapSeeAlso = ReplaceNoCase(ldapSeeAlso, "{firstname}", ldapFirstName, "ALL")>
<cfset ldapSeeAlso = ReplaceNoCase(ldapSeeAlso, "{lastname}", ldapLastName, "ALL")>
<cfset ldapSeeAlso = ReplaceNoCase(ldapSeeAlso, "{email}", ldapEmail, "ALL")>
</cfif>

<!--- One LDIF line each: no line breaks or other control characters. --->
<cfset ldapSeeAlso = REReplace(ldapSeeAlso, "[\x00-\x1F\x7F]", "", "ALL")>
<cfset ldapRemoteauthDomain = REReplace(ldapRemoteauthDomain, "[\x00-\x1F\x7F]", "", "ALL")>

<cftry>

<!--- READ THE LDAP ADDUSER REMOTEAUTH TEMPLATE --->
<cffile action="read" file="/opt/hermes/templates/ldap_adduser_remoteauth.ldif" variable="ldapUserTemplate">

<!--- DEFAULT DISPLAY NAME TO "firstName lastName" when caller did not provide one --->
<cfparam name="ldapDisplayName" default="#ldapFirstName# #ldapLastName#">


<!--- REPLACE PLACEHOLDERS WITH ACTUAL VALUES --->
<cfset ldapUserLdif = ldapUserTemplate>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_USERNAME", ldapUsername, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_FIRSTNAME", ldapFirstName, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_LASTNAME", ldapLastName, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_DISPLAYNAME", ldapDisplayName, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_EMAIL", ldapEmail, "ALL")>
<cfset ldapUserLdif = Replace(ldapUserLdif, "THE_SEEALSO", ldapSeeAlso, "ALL")>
<cfset ldapUserLdif = Replace(ldapUserLdif, "THE_DOMAIN", ldapRemoteauthDomain, "ALL")>

<!--- WRITE THE POPULATED LDIF TO THE CUSTOM DIRECTORY (MOUNTED IN LDAP CONTAINER) --->
<cffile action="write"
    file="/opt/hermes/tmp/#customtrans3#_adduser_remoteauth.ldif"
    output="#ldapUserLdif#"
    addNewLine="no">

<!--- EXECUTE LDAPADD IN THE LDAP CONTAINER --->
<cfexecute name="/usr/local/bin/docker"
    arguments="exec hermes_ldap ldapadd -Y EXTERNAL -H ldapi://%2Fvar%2Frun%2Fslapd%2Fldapi -f /opt/hermes/tmp/#customtrans3#_adduser_remoteauth.ldif"
    variable="ldapAddResult"
    errorVariable="ldapAddError"
    timeout="60">
</cfexecute>

<!--- CLEANUP: DELETE THE TEMP LDIF FILE --->
<cfset fileToDelete = "/opt/hermes/tmp/#customtrans3#_adduser_remoteauth.ldif">
<cfif fileExists(fileToDelete)>
    <cffile action="delete" file="#fileToDelete#">
</cfif>

<!--- RE-INITIALIZE IF CFEXECUTE UNSET THE ERROR VARIABLE (Lucee behavior
     with no stderr). Same pattern as ldap_add_user.cfm. --->
<cfif NOT isDefined("ldapAddError")>
    <cfset ldapAddError = "">
</cfif>

<!--- CHECK FOR ERRORS --->
<cfif ldapAddError CONTAINS "Already exists">
    <cfset ldapUserExists = true>
<cfelse>
    <cfset ldapUserExists = false>
</cfif>

<cfcatch type="any">
    <!--- CLEANUP ON ERROR --->
    <cfset fileToDelete = "/opt/hermes/tmp/#customtrans3#_adduser_remoteauth.ldif">
    <cfif fileExists(fileToDelete)>
        <cffile action="delete" file="#fileToDelete#">
    </cfif>

    <!--- Safely get ldapAddError if it exists --->
    <cfset errorDetail = "">
    <cfif isDefined("ldapAddError")>
        <cfset errorDetail = ldapAddError>
    </cfif>

    <!--- CHECK IF USER ALREADY EXISTS - This is not a fatal error --->
    <cfif errorDetail CONTAINS "Already exists" OR cfcatch.detail CONTAINS "Already exists">
        <cfset ldapUserExists = true>
        <!--- Don't abort - let calling code handle the existing user --->
    <cfelse>
        <cfset m="LDAP Add User RemoteAuth: #cfcatch.message# | Detail: #cfcatch.detail# | LDAP Error: #errorDetail#">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
</cfcatch>

</cftry>
