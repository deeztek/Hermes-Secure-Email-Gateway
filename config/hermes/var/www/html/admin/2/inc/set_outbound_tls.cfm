<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

SET OUTBOUND TLS
Stores the TLS level for mail Hermes sends (smtp_tls_security_level in main.cf).

Without a relay host it follows SMTP TLS Mode on the SMTP TLS Settings page.
With one, the Relay Host page sets it.

Some installs that came from a legacy server hold the setting twice. Only one
row may be enabled, or main.cf would get "may, may".

Input:  outboundTlsMode  "", "may" or "encrypt". "" turns outbound TLS off.
The caller regenerates the Postfix configuration.

Called from: edit_smtp_tls_settings.cfm, edit_relay_host_settings.cfm
--->

<cfif NOT ListFind("may,encrypt", outboundTlsMode)>
    <cfset outboundTlsMode = "">
</cfif>

<cfquery name="getOutboundTlsRows" datasource="hermes">
SELECT (SELECT MAX(id) FROM parameters WHERE parameter = 'smtp_tls_security_level' AND child = '2') AS parent_id,
       (SELECT MAX(id) FROM parameters WHERE parent_name = 'smtp_tls_security_level' AND child = '1') AS child_id
</cfquery>

<cfquery datasource="hermes">
UPDATE parameters
   SET enabled = '0', applied = '2', action = 'APPLY'
 WHERE (parameter = 'smtp_tls_security_level' AND child = '2')
    OR (parent_name = 'smtp_tls_security_level' AND child = '1')
</cfquery>

<cfif outboundTlsMode NEQ "" AND Val(getOutboundTlsRows.parent_id) GT 0 AND Val(getOutboundTlsRows.child_id) GT 0>
    <cfquery datasource="hermes">
    UPDATE parameters SET enabled = '1'
     WHERE id = <cfqueryparam cfsqltype="cf_sql_integer" value="#getOutboundTlsRows.parent_id#">
    </cfquery>
    <cfquery datasource="hermes">
    UPDATE parameters
       SET enabled = '1',
           parameter = <cfqueryparam cfsqltype="cf_sql_varchar" value="#outboundTlsMode#">
     WHERE id = <cfqueryparam cfsqltype="cf_sql_integer" value="#getOutboundTlsRows.child_id#">
    </cfquery>
</cfif>
