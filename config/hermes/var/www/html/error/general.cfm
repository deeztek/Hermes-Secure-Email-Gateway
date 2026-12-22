<!---
Hermes SEG general error page (#317). Lucee runs this, server-wide, for any
uncaught error, in place of its own error page (which shows the Lucee version,
file paths, code and a stack trace). Set by cfconfig_generalErrorTemplate in
server.json. Not reachable through nginx.

Lucee logs the error to exception.log before this runs, whatever this page
shows. The Admin Console (behind Authelia, admins only) and /schedule/ (not
routed by nginx; its output goes to the Ofelia logs) keep Lucee's detailed
page so errors there stay easy to diagnose. Every other path, including the
public /main/ and /user-auth/ and the User Console, gets the generic page.
--->
<cfset variables.errPath = LCase(cgi.script_name)>
<cfif Left(variables.errPath, 7) EQ "/admin/" OR Left(variables.errPath, 10) EQ "/schedule/">
    <cfinclude template="/lucee/templates/error/error.cfm">
<cfelse>
    <cfheader statuscode="500" statustext="Internal Server Error">
    <cfset variables.errCode = "500">
    <cfset variables.errTitle = "Something went wrong">
    <cfset variables.errText = "The server could not complete your request. Please try again. If it keeps happening, contact your administrator.">
    <cfinclude template="page.cfm">
</cfif>
