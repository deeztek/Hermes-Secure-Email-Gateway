<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

VALIDATE A REMOTEAUTH DOMAIN MAPPING (add and edit)

Used by view_remoteauth.cfm (add_mapping) and edit_remoteauth_mapping.cfm
(update_mapping). The domain and server go into the OpenLDAP cn=config entry
(olcRemoteAuthMapping) and every remote user's LDIF; the DN pattern becomes
each user's seeAlso line. A line break or stray character in any of them
breaks those files, so they are checked here before anything is saved.

Reads:  form.domain_name, form.server_address, form.server_port,
        form.remote_dn_pattern, form.description
Sets:   raMapError : "" when valid, otherwise the message to show
--->
<cfinclude template="unsafe_text_chars.cfm">

<cfparam name="form.domain_name" default="">
<cfparam name="form.server_address" default="">
<cfparam name="form.server_port" default="">
<cfparam name="form.remote_dn_pattern" default="">
<cfparam name="form.description" default="">

<cfset raHostRegex = "^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$">
<cfset raMapError = "">

<cfset _raDomain = Trim(form.domain_name)>
<cfset _raServer = Trim(form.server_address)>
<cfset _raPort = Trim(form.server_port)>
<cfset _raPattern = Trim(form.remote_dn_pattern)>
<cfset _raDesc = Trim(form.description)>

<cfif _raDomain EQ "" OR Len(_raDomain) GT 253 OR REFind(raHostRegex, _raDomain) EQ 0>
    <cfset raMapError = "The Domain Name is not valid. Use a domain name such as domain.tld (letters, numbers, dots and dashes).">
<cfelseif _raServer EQ "" OR Len(_raServer) GT 253
          OR (REFind(raHostRegex, _raServer) EQ 0 AND REFind("^\[[0-9A-Fa-f:.]{2,45}\]$", _raServer) EQ 0)>
    <cfset raMapError = "The Server Address is not valid. Enter a host name or IPv4 address (an IPv6 address goes in square brackets), without ldap:// or a port.">
<cfelseif _raPort NEQ "" AND (NOT IsValid("integer", _raPort) OR _raPort LT 1 OR _raPort GT 65535)>
    <cfset raMapError = "The Port must be a number from 1 to 65535.">
<cfelseif _raPattern EQ "" OR Len(_raPattern) GT 512 OR Find("=", _raPattern) EQ 0
          OR REFind(unsafeTextRegex, _raPattern) GT 0>
    <cfset raMapError = "The Remote DN Pattern is not valid. It must be a DN such as uid={username},ou=users,dc=domain,dc=tld, up to 512 characters, without #unsafeTextShown# or line breaks.">
<cfelseif Len(_raDesc) GT 255 OR REFind(unsafeTextRegex, _raDesc) GT 0>
    <cfset raMapError = "The Description cannot be longer than 255 characters or contain #unsafeTextShown# or line breaks.">
</cfif>
