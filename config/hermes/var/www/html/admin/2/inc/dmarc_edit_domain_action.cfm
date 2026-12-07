<!---
Hermes Secure Email Gateway - DMARC Edit Domain Action Handler
Expects: form.id, form.domain, form.note
--->

<cfif NOT StructKeyExists(form, "id") OR NOT isValid("integer", form.id)>
  <cfset session.m = 20>
  <cflocation url="view_dmarc_settings.cfm" addtoken="no">
</cfif>

<cfif NOT StructKeyExists(form, "domain") OR trim(form.domain) is "">
  <cfset session.m = 16>
  <cflocation url="view_dmarc_settings.cfm" addtoken="no">
</cfif>

<!--- Note: free text shown in the console --->
<cfinclude template="./unsafe_text_chars.cfm">
<cfparam name="form.note" default="">
<cfif REFind(unsafeTextRegex, form.note) GT 0 OR Len(trim(form.note)) GT 255>
  <cfset session.m = 21>
  <cflocation url="view_dmarc_settings.cfm" addtoken="no">
</cfif>

<!--- Validate domain format (host name only; it is written into the
     OpenDMARC ignore list) --->
<cfset form.domain = LCase(trim(form.domain))>
<cfset ip_pattern = "^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(?:\/\d{1,2})?$">
<cfif Len(form.domain) GT 253 OR REFind("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", form.domain) EQ 0 OR REFind(ip_pattern, form.domain)>
  <cfset session.m = 17>
  <cflocation url="view_dmarc_settings.cfm" addtoken="no">
</cfif>

<!--- Check for duplicates (excluding current entry) --->
<cfquery name="checkexists" datasource="hermes">
  SELECT id FROM dmarc_domains
  WHERE domain = <cfqueryparam cfsqltype="cf_sql_varchar" value="#form.domain#">
    AND id <> <cfqueryparam value="#form.id#" cfsqltype="cf_sql_integer">
</cfquery>

<cfif checkexists.recordcount GTE 1>
  <cfset session.m = 14>
  <cflocation url="view_dmarc_settings.cfm" addtoken="no">
</cfif>

<cfinclude template="./dmarc_edit_domain.cfm">
<cfinclude template="./dmarc_generate_domains.cfm">
<cfinclude template="./restart_opendmarc.cfm">

<cfset session.m = 15>

<cflocation url="view_dmarc_settings.cfm" addtoken="no">
