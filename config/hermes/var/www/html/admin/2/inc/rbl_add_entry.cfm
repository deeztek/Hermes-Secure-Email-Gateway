
<!---
Hermes Secure Email Gateway - RBL Add Entry Action Handler
Adds a new RBL block/allow list entry to the parameters table.
Expects: form.rbl_host, form.rbl_weight, form.rbl_type
Scopes by parent_name = postscreen_dnsbl_sites; no id lookup needed.
--->

<cfif NOT StructKeyExists(form, "rbl_host") OR trim(form.rbl_host) is "">
  <cfset session.m = 10>
  <cflocation url="view_rbl_configuration.cfm" addtoken="no">
</cfif>

<cfset rblHost = trim(form.rbl_host)>
<cfset rblWeight = 1>
<cfif StructKeyExists(form, "rbl_weight") AND IsNumeric(form.rbl_weight)>
  <cfset rblWeight = Int(form.rbl_weight)>
</cfif>
<cfset rblType = "block">
<cfif StructKeyExists(form, "rbl_type")><cfset rblType = form.rbl_type></cfif>

<!--- The whole entry goes into postscreen_dnsbl_sites in main.cf: a host
     name, optionally followed by a Postfix reply filter (=127.0.0.2,
     =127.0.0.[2..11], =127.0.0.[2;4]). Nothing else. --->
<cfset eqPos = Find("=", rblHost)>
<cfif eqPos GT 0>
  <cfset hostPart = Left(rblHost, eqPos - 1)>
<cfelse>
  <cfset hostPart = rblHost>
</cfif>
<cfif NOT (IsValid("email", "test@" & hostPart) AND Len(rblHost) LTE 255 AND REFind("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(=[0-9.\[\];]+)?$", rblHost) GT 0)>
  <cfset session.m = 11>
  <cflocation url="view_rbl_configuration.cfm" addtoken="no">
</cfif>

<!--- Check for duplicates --->
<cfquery name="checkDup" datasource="hermes">
  SELECT COUNT(*) as cnt FROM parameters
  WHERE parameter LIKE <cfqueryparam value="%#rblHost#%" cfsqltype="cf_sql_varchar">
    AND child = '1' AND parent_name = <cfqueryparam value="postscreen_dnsbl_sites" cfsqltype="cf_sql_varchar">
</cfquery>
<cfif checkDup.cnt GT 0>
  <cfset session.m = 12>
  <cflocation url="view_rbl_configuration.cfm" addtoken="no">
</cfif>

<!--- Get next order --->
<cfquery name="getMaxOrder" datasource="hermes">
  SELECT COALESCE(MAX(order1), 0) as maxOrder FROM parameters
  WHERE parent_name = <cfqueryparam value="postscreen_dnsbl_sites" cfsqltype="cf_sql_varchar"> AND child = '1'
</cfquery>
<cfset nextOrder = getMaxOrder.maxOrder + 1>

<!--- Set weight: positive for block, negative for allow --->
<cfif rblType is "allow">
  <cfset actualWeight = -Abs(rblWeight)>
  <cfset paramValue = rblHost & "*-" & Abs(rblWeight)>
<cfelse>
  <cfset actualWeight = Abs(rblWeight)>
  <cfset paramValue = rblHost & "*" & Abs(rblWeight)>
</cfif>

<cfquery datasource="hermes">
  INSERT INTO parameters (parameter, parent_name, module, editable, conf_file, child, order1, enabled, weight, applied, action)
  VALUES (
    <cfqueryparam value="#paramValue#" cfsqltype="cf_sql_varchar">,
    'postscreen_dnsbl_sites',
    'postfix', '1', 'main.cf',
    '1',
    <cfqueryparam value="#nextOrder#" cfsqltype="cf_sql_integer">,
    '1',
    <cfqueryparam value="#actualWeight#" cfsqltype="cf_sql_integer">,
    '1', 'NONE'
  )
</cfquery>

<!--- Immediately generate and apply Postfix configuration --->
<cftry>
  <cfinclude template="generate_postfix_configuration.cfm">
  <cfset session.m = 1>
  <cfcatch type="any">
    <cfset session.m = 4>
  </cfcatch>
</cftry>
<cflocation url="view_rbl_configuration.cfm" addtoken="no">
