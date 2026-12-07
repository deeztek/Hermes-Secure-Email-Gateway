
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
ADD USER TO LDAP
Requires the following variables to be set before including:
- ldapUsername: The username (cn and uid)
- ldapFirstName: User's first name (givenName)
- ldapLastName: User's last name (sn)
- ldapEmail: User's email address (mail)
- ldapPassword: The Argon2 password hash from generate_ldap_password.cfm
Optional:
- ldapDisplayName: User's display name (displayName attribute).
  Defaults to "ldapFirstName ldapLastName" for backward compatibility.
--->

<!--- GENERATE CUSTOMTRANS FOR UNIQUE TEMP FILENAMES --->
<cfinclude template="generate_customtrans.cfm">

<!--- INITIALIZE ERROR VARIABLES --->
<cfset ldapAddResult = "">
<cfset ldapAddError = "">

<cftry>

<!--- READ THE LDAP ADDUSER TEMPLATE --->
<cffile action="read" file="/opt/hermes/templates/ldap_adduser.ldif" variable="ldapUserTemplate">

<!--- DEFAULT DISPLAY NAME TO "firstName lastName" when caller did not provide one --->
<cfparam name="ldapDisplayName" default="#ldapFirstName# #ldapLastName#">

<!--- Names come from forms and from the database (including rows saved
     before unsafe_text_chars.cfm existed); strip what this file cannot hold. --->
<cfinclude template="unsafe_text_chars.cfm">
<cfif IsDefined("ldapFirstName")><cfset ldapFirstName = REReplace(ldapFirstName, unsafeTextRegex, "", "ALL")></cfif>
<cfif IsDefined("ldapLastName")><cfset ldapLastName = REReplace(ldapLastName, unsafeTextRegex, "", "ALL")></cfif>
<cfif IsDefined("ldapDisplayName")><cfset ldapDisplayName = REReplace(ldapDisplayName, unsafeTextRegex, "", "ALL")></cfif>

<!--- REPLACE PLACEHOLDERS WITH ACTUAL VALUES --->
<cfset ldapUserLdif = ldapUserTemplate>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_USERNAME", ldapUsername, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_FIRSTNAME", ldapFirstName, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_LASTNAME", ldapLastName, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_DISPLAYNAME", ldapDisplayName, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_EMAIL", ldapEmail, "ALL")>
<cfset ldapUserLdif = REReplace(ldapUserLdif, "THE_PASSWORD", ldapPassword, "ALL")>

<!--- WRITE THE POPULATED LDIF TO THE CUSTOM DIRECTORY (MOUNTED IN LDAP CONTAINER) --->
<cffile action="write"
    file="/opt/hermes/tmp/#customtrans3#_adduser.ldif"
    output="#ldapUserLdif#"
    addNewLine="no">

<!--- EXECUTE LDAPADD IN THE LDAP CONTAINER --->
<cfexecute name="/usr/local/bin/docker"
    arguments="exec hermes_ldap ldapadd -Y EXTERNAL -H ldapi://%2Fvar%2Frun%2Fslapd%2Fldapi -f /opt/hermes/tmp/#customtrans3#_adduser.ldif"
    variable="ldapAddResult"
    errorVariable="ldapAddError"
    timeout="60">
</cfexecute>

<!--- CLEANUP: DELETE THE TEMP LDIF FILE --->
<cfset fileToDelete = "/opt/hermes/tmp/#customtrans3#_adduser.ldif">
<cfif fileExists(fileToDelete)>
    <cffile action="delete" file="#fileToDelete#">
</cfif>

<!--- RE-INITIALIZE IF CFEXECUTE UNSET THE ERROR VARIABLE (Lucee behavior with no stderr) --->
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
    <cfset fileToDelete = "/opt/hermes/tmp/#customtrans3#_adduser.ldif">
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
        <cfset m="LDAP Add User: #cfcatch.message# | Detail: #cfcatch.detail# | LDAP Error: #errorDetail#">
        <cfinclude template="error.cfm">
        <cfabort>
    </cfif>
</cfcatch>

</cftry>
