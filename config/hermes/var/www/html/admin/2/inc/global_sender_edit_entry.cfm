<!---
Hermes Secure Email Gateway - Global Sender Rules Edit Entry Action Handler
Updates the sender and type for an existing entry, then immediately writes config files and reloads services.
Expects: form.edit_id (integer), form.edit_sender (new sender value), form.edit_type (block/allow)
--->

<cfif StructKeyExists(form, "edit_id") AND IsNumeric(form.edit_id)>
  <!--- Type: block or allow only --->
  <cfif NOT StructKeyExists(form, "edit_type") OR NOT ListFind("block,allow", form.edit_type)>
    <cfset session.m = 32>
    <cflocation url="view_global_sender_block_allow.cfm" addtoken="no">
  </cfif>

  <!--- Update the transport based on type --->
  <cfset newTransport = "">
  <cfif form.edit_type is "allow">
    <cfset newTransport = "FILTER amavis:[hermes_mail_filter]:10030">
  </cfif>

  <!--- Auto-prepend @ for bare domains --->
  <cfset editSender = trim(form.edit_sender)>
  <cfset isAtDomain = Left(editSender, 1) is "@">
  <cfset isDotDomain = Left(editSender, 1) is ".">
  <cfset isEmail = NOT isAtDomain AND REFind("[@]", editSender) GT 0>
  <!--- Same checks as global_sender_add_entries.cfm. The sender is written,
       one per line, into /etc/postfix/amavis_senderbypass and the Amavis
       white/black lists, so it must be a single address or domain. --->
  <cfif isEmail>
    <cfset editSenderOk = IsValid("email", editSender)>
  <cfelseif isAtDomain OR isDotDomain>
    <cfset editSenderOk = Len(editSender) GT 1 AND IsValid("email", "test@" & Mid(editSender, 2, Len(editSender)))>
  <cfelse>
    <cfset editSenderOk = IsValid("email", "test@" & editSender)>
  </cfif>
  <cfif NOT editSenderOk OR REFind("[\s\x00-\x1F\x7F]", editSender) GT 0>
    <cfset session.m = 31>
    <cflocation url="view_global_sender_block_allow.cfm" addtoken="no">
  </cfif>
  <cfif NOT isAtDomain AND NOT isDotDomain AND NOT isEmail AND Len(editSender) GT 0>
    <cfset editSender = "@" & editSender>
  </cfif>

  <cfquery datasource="hermes">
    UPDATE amavis_sender_bypass
    SET sender    = <cfqueryparam value="#editSender#" cfsqltype="cf_sql_varchar">,
        type      = <cfqueryparam value="#form.edit_type#"         cfsqltype="cf_sql_varchar">,
        transport = <cfqueryparam value="#newTransport#"           cfsqltype="cf_sql_varchar">
    WHERE id = <cfqueryparam value="#form.edit_id#" cfsqltype="cf_sql_integer">
  </cfquery>

  <!--- Write config files and reload services --->
  <cfinclude template="./global_sender_write_and_reload.cfm">
  <cfif session.applySuccess>
    <cfset session.m = 5>
  <cfelse>
    <cfset session.m = 4>
  </cfif>
</cfif>
<cflocation url="view_global_sender_block_allow.cfm" addtoken="no">
