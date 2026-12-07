<!DOCTYPE html>

<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2025. All Rights Reserved.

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

<html lang="en">

<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Hermes SEG | Network Aliases</title>

  <cfinclude template="./inc/html_head.cfm" />

</head>
<body class="layout-fixed sidebar-expand-lg bg-body-tertiary">
<div class="app-wrapper">

  <cfinclude template="./inc/top_navbar.cfm" />
  <cfinclude template="./inc/main_sidebar.cfm" />

  <main class="app-main">
    <div class="content-header">
      <div class="container-fluid">
        <div class="row mb-2">
          <div class="col-sm-6">
            <h1 class="m-0">Network Aliases</h1>
          </div>
          <div class="col-sm-6">
            <ol class="breadcrumb float-sm-end">
              <li class="breadcrumb-item"><a href="#">Home</a></li>
              <li class="breadcrumb-item active">Network Aliases</li>
            </ol>
          </div>
        </div>
      </div>
    </div>

    <div class="content">
      <div class="container-fluid">

<cfparam name="m" default="0">
<cfif StructKeyExists(session, "m")>
  <cfif session.m is not "">
    <cfset m = session.m>
  </cfif>
</cfif>

<cfparam name="action" default="">
<cfif StructKeyExists(form, "action")>
  <cfset action = form.action>
</cfif>

<cfparam name="detail_alias_id" default="0">
<cfif StructKeyExists(url, "alias")>
  <cfif IsNumeric(url.alias)>
    <cfset detail_alias_id = url.alias>
  </cfif>
</cfif>

<!---
  Message codes for this page use the 60s so they cannot be confused with
  another page's codes if a redirect ever lands here with a stale session.m.
--->

<!--- ==================================================================
      VALIDATION HELPERS
      ==================================================================
      A CIDR is validated before it reaches the database rather than after,
      because these rows are rendered into Postfix and fail2ban lookup files
      where a malformed line is not rejected loudly, it just quietly fails to
      match. cfqueryparam covers injection; this covers correctness.
--->
<cfinclude template="./inc/cidr_validate.cfm">

<cffunction name="stampRangesChanged" returntype="void" output="false">
  <cfargument name="aliasId" type="numeric" required="true">
  <!--- The range set moved. Every consumer's rendered file is now stale until
       someone applies on that page, and network_alias_applied says which ones.
       Stamped by every path that changes ranges, by hand or by resolver, because
       the consequence does not depend on who did it. --->
  <cfquery datasource="hermes">
    UPDATE network_aliases SET ranges_changed_at = NOW(6)
    WHERE id = <cfqueryparam value="#arguments.aliasId#" cfsqltype="cf_sql_integer">
  </cfquery>
</cffunction>

<cffunction name="aliasReferenceCount" returntype="numeric" output="false">
  <cfargument name="aliasId" type="numeric" required="true">
  <!---
    Guarded rather than cascading, matching #320: an alias in use cannot be
    deleted until the references are gone.

    One clause per consumer, and every consumer stores the alias NAME rather
    than its id, so each clause joins on name: Relay Networks (parameters,
    network_entry = '2'), Network Block-Allow (postscreen_access,
    entry_type = 'alias'), and the Intrusion Prevention whitelist
    (intrusion_prevention_whitelist, entry_type = 'alias').

    A new consumer that does not add its clause here leaves the guard blind to
    it, and deleting the alias silently empties that consumer's list on the
    next render. Add it in three places: here, get_alias_consumers in
    inc/get_network_aliases.cfm, and aliasConsumers() in
    schedule/refresh_network_aliases.cfm.
  --->
  <cfset var refs = "">
  <cfquery name="refs" datasource="hermes">
    SELECT
      (SELECT COUNT(*) FROM parameters p JOIN network_aliases a ON a.name = p.parameter
        WHERE p.parent_name = 'mynetworks' AND p.child = '1' AND p.network_entry = '2'
          AND a.id = <cfqueryparam value="#arguments.aliasId#" cfsqltype="cf_sql_integer">)
    + (SELECT COUNT(*) FROM postscreen_access s JOIN network_aliases a ON a.name = s.sender
        WHERE s.entry_type = 'alias'
          AND a.id = <cfqueryparam value="#arguments.aliasId#" cfsqltype="cf_sql_integer">)
    + (SELECT COUNT(*) FROM intrusion_prevention_whitelist w JOIN network_aliases a ON a.name = w.ip_cidr
        WHERE w.entry_type = 'alias'
          AND a.id = <cfqueryparam value="#arguments.aliasId#" cfsqltype="cf_sql_integer">)
      AS c
  </cfquery>
  <cfreturn refs.c>
</cffunction>

<!--- ==================================================================
      ACTIONS
      ==================================================================
      Every branch that sets session.m ends in a cflocation. Without it the
      redirect never happens and the alert never fires.
--->

<cfinclude template="./inc/unsafe_text_chars.cfm">

<!--- ---- add an alias ---- --->
<cfif action is "add_alias">
  <cfset theName = Trim(form.alias_name)>
  <cfset theDesc = Trim(form.alias_description)>
  <cfset theType = Trim(form.source_type)>
  <cfset theSource = Trim(form.source_value)>
  <cfset theEnabled = 0>
  <cfif StructKeyExists(form, "alias_enabled")>
    <cfset theEnabled = 1>
  </cfif>

  <cfif theName is "">
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <cfif theType is not "static" AND theType is not "spf">
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <cfif theType is "spf" AND theSource is "">
    <cfset session.m = 61>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <!--- Name and description are free text shown in the console and inside
       onclick handlers. The SPF hostname is passed to dig as an argument:
       a host name only. --->
  <cfif REFind(unsafeTextRegex, theName) GT 0 OR Len(theName) GT 128
        OR REFind(unsafeTextRegex, theDesc) GT 0 OR Len(theDesc) GT 255>
    <cfset session.m = 76>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <cfif theType is "spf" AND (Len(theSource) GT 253 OR REFind("^[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?(\.[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?)+\.?$", theSource) EQ 0)>
    <cfset session.m = 77>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <cfquery name="check_alias_name" datasource="hermes">
    SELECT id FROM network_aliases
    WHERE name = <cfqueryparam value="#theName#" cfsqltype="cf_sql_varchar">
  </cfquery>
  <cfif check_alias_name.recordcount GT 0>
    <cfset session.m = 62>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <cfquery name="insert_alias" datasource="hermes">
    INSERT INTO network_aliases (name, description, source_type, source_value, enabled)
    VALUES (
      <cfqueryparam value="#theName#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#theDesc#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#theType#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#theSource#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#theEnabled#" cfsqltype="cf_sql_integer">
    )
  </cfquery>

  <!--- Enabling an SPF alias should make it work, not leave it empty until 03:30. --->
  <cfif theEnabled EQ 1 AND theType is "spf">
    <cfquery name="get_new_alias_id" datasource="hermes">
      SELECT id FROM network_aliases
      WHERE name = <cfqueryparam value="#theName#" cfsqltype="cf_sql_varchar">
    </cfquery>
    <cfif get_new_alias_id.recordcount GTE 1>
      <cfset resolveOneAlias(get_new_alias_id.id)>
    </cfif>
  </cfif>

  <cfset session.m = 63>
  <cflocation url="view_network_aliases.cfm" addtoken="no">
</cfif>

<!--- ---- edit an alias ---- --->
<cfif action is "edit_alias">
  <cfset theId = form.alias_id>
  <cfset theName = Trim(form.alias_name)>
  <cfset theDesc = Trim(form.alias_description)>
  <cfset theType = Trim(form.source_type)>
  <cfset theSource = Trim(form.source_value)>
  <cfset theEnabled = 0>
  <cfif StructKeyExists(form, "alias_enabled")>
    <cfset theEnabled = 1>
  </cfif>

  <cfif NOT IsNumeric(theId) OR theName is "">
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <cfif theType is not "static" AND theType is not "spf">
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <cfif theType is "spf" AND theSource is "">
    <cfset session.m = 61>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <!--- Name and description are free text shown in the console and inside
       onclick handlers. The SPF hostname is passed to dig as an argument:
       a host name only. --->
  <cfif REFind(unsafeTextRegex, theName) GT 0 OR Len(theName) GT 128
        OR REFind(unsafeTextRegex, theDesc) GT 0 OR Len(theDesc) GT 255>
    <cfset session.m = 76>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <cfif theType is "spf" AND (Len(theSource) GT 253 OR REFind("^[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?(\.[A-Za-z0-9_]([A-Za-z0-9_-]*[A-Za-z0-9_])?)+\.?$", theSource) EQ 0)>
    <cfset session.m = 77>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <cfquery name="check_alias_name" datasource="hermes">
    SELECT id FROM network_aliases
    WHERE name = <cfqueryparam value="#theName#" cfsqltype="cf_sql_varchar">
    AND id <> <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">
  </cfquery>
  <cfif check_alias_name.recordcount GT 0>
    <cfset session.m = 62>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <!---
    An alias in use can be neither disabled nor renamed, for the same reason it
    cannot be deleted.

    DISABLE: every consumer expands only `enabled = 1`, so disabling empties the
    alias out of Relay Networks, the postscreen access list and fail2ban's
    ignoreip the next time each of those files is written. Nothing warns anyone,
    and the files do not change at the moment you disable, so the effect lands
    later, at whatever unrelated save happens to regenerate them.

    RENAME: consumers store the NAME, not the id. Renaming leaves three rows
    pointing at a name that no longer exists, each of which expands to nothing.

    Remove the references first. The Used by column says where they are.
  --->
  <cfquery name="current_alias" datasource="hermes">
    SELECT name, enabled FROM network_aliases
    WHERE id = <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">
  </cfquery>
  <cfif current_alias.recordcount GTE 1 AND aliasReferenceCount(theId) GT 0>
    <cfif theEnabled EQ 0 AND current_alias.enabled EQ 1>
      <cfset session.m = 72>
      <cflocation url="view_network_aliases.cfm" addtoken="no">
    </cfif>
    <cfif Compare(theName, current_alias.name) NEQ 0>
      <cfset session.m = 73>
      <cflocation url="view_network_aliases.cfm" addtoken="no">
    </cfif>
  </cfif>

  <cfquery name="update_alias" datasource="hermes">
    UPDATE network_aliases
    SET name = <cfqueryparam value="#theName#" cfsqltype="cf_sql_varchar">,
        description = <cfqueryparam value="#theDesc#" cfsqltype="cf_sql_varchar">,
        source_type = <cfqueryparam value="#theType#" cfsqltype="cf_sql_varchar">,
        source_value = <cfqueryparam value="#theSource#" cfsqltype="cf_sql_varchar">,
        enabled = <cfqueryparam value="#theEnabled#" cfsqltype="cf_sql_integer">,
        updated_at = NOW()
    WHERE id = <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">
  </cfquery>

  <cfif theEnabled EQ 1 AND theType is "spf">
    <cfset resolveOneAlias(theId)>
  </cfif>

  <cfset session.m = 64>
  <cflocation url="view_network_aliases.cfm" addtoken="no">
</cfif>

<!--- ---- delete an alias ---- --->
<cfif action is "delete_alias">
  <cfset theId = form.alias_id>
  <cfif NOT IsNumeric(theId)>
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <!---
    Guarded, not cascading: an alias with references cannot be deleted. Three
    consumers count toward that, and edit_alias applies the same guard to
    disabling and renaming. See #320 for the same shape on domain delete.
  --->
  <cfif aliasReferenceCount(theId) GT 0>
    <cfset session.m = 65>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <cfquery name="delete_alias_entries" datasource="hermes">
    DELETE FROM network_alias_entries
    WHERE alias_id = <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">
  </cfquery>
  <cfquery name="delete_the_alias" datasource="hermes">
    DELETE FROM network_aliases
    WHERE id = <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">
  </cfquery>

  <cfset session.m = 66>
  <cflocation url="view_network_aliases.cfm" addtoken="no">
</cfif>

<!---
  resolveOneAlias: trigger the scheduled resolver for a single alias.

  Used by the per-alias Resolve button and, more importantly, straight after an
  alias is enabled. Enabling something should make it work; nobody wants to enable
  an alias and then hunt for a second button to make it do anything.

  Best-effort by design. A failed resolve is recorded against the alias itself by
  the schedule page (last_status / last_message), which the row already displays,
  so swallowing the error here loses nothing.
--->
<cffunction name="resolveOneAlias" returntype="void" output="false">
  <cfargument name="aliasId" type="numeric" required="true">
  <cftry>
    <cfhttp method="GET"
            url="http://localhost:8888/schedule/refresh_network_aliases.cfm?alias=#arguments.aliasId#"
            timeout="120"
            result="oneResult">
    </cfhttp>
    <cfcatch type="any">
      <cflog file="hermes" type="error"
        text="view_network_aliases.cfm: resolve of alias #arguments.aliasId# failed: #cfcatch.message#">
    </cfcatch>
  </cftry>
</cffunction>

<!--- ---- resolve ONE alias on demand ---- --->
<cfif action is "resolve_one">
  <cfif IsNumeric(form.alias_id)>
    <cfset resolveOneAlias(form.alias_id)>
    <cfset session.m = 71>
  <cfelse>
    <cfset session.m = 60>
  </cfif>
  <cflocation url="view_network_aliases.cfm?alias=#form.alias_id#" addtoken="no">
</cfif>

<!--- ---- resolve every enabled SPF alias now ----
      The scheduled job runs nightly. Without this an admin who enables an alias sees
      an empty list and has nothing to click, on a page whose whole point is that it
      maintains itself. Same pattern as inc/run_update_check.cfm: call the schedule
      page over localhost and let it do the work, so there is one implementation. --->
<cfif action is "resolve_now">
  <cftry>
    <cfhttp method="GET"
            url="http://localhost:8888/schedule/refresh_network_aliases.cfm"
            timeout="180"
            result="resolveResult">
    </cfhttp>
    <cfif resolveResult.status_code NEQ 200>
      <cflog file="hermes" type="error"
        text="view_network_aliases.cfm: resolver returned status #resolveResult.status_code#">
      <cfset session.m = 70>
    <cfelse>
      <cfset session.m = 71>
    </cfif>
    <cfcatch type="any">
      <cflog file="hermes" type="error" text="view_network_aliases.cfm: resolver failed: #cfcatch.message#">
      <cfset session.m = 70>
    </cfcatch>
  </cftry>
  <cflocation url="view_network_aliases.cfm" addtoken="no">
</cfif>

<!--- ---- add ranges to a static alias ---- --->
<cfif action is "add_entries">
  <cfset theId = form.alias_id>
  <cfset rawEntries = form.entries>
  <cfif NOT IsNumeric(theId)>
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <cfset addedCount = 0>
  <cfset badCount = 0>
  <cfset badDetail = "">
  <cfloop list="#rawEntries#" index="oneEntry" delimiters="#Chr(10)##Chr(13)#,">
    <cfset oneEntry = Trim(oneEntry)>
    <cfif oneEntry is not "">
      <cfset oneCheck = cidrCheck(oneEntry)>
      <cfif NOT oneCheck.ok>
        <cfset badCount = badCount + 1>
        <cfset badDetail = badDetail & EncodeForHTML(oneEntry) & ": " & EncodeForHTML(oneCheck.error)>
        <cfif Len(oneCheck.suggest)>
          <cfset badDetail = badDetail & ". Did you mean " & EncodeForHTML(oneCheck.suggest) & "?">
        </cfif>
        <cfset badDetail = badDetail & "<br>">
      <cfelse>
        <cfset oneEntry = oneCheck.cidr>
        <cfset theFamily = oneCheck.family>
        <cfquery name="insert_entry" datasource="hermes">
          INSERT IGNORE INTO network_alias_entries (alias_id, cidr, family, origin)
          VALUES (
            <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">,
            <cfqueryparam value="#oneEntry#" cfsqltype="cf_sql_varchar">,
            <cfqueryparam value="#theFamily#" cfsqltype="cf_sql_varchar">,
            <cfqueryparam value="manual" cfsqltype="cf_sql_varchar">
          )
        </cfquery>
        <cfset addedCount = addedCount + 1>
      </cfif>
    </cfif>
  </cfloop>

  <cfif addedCount GT 0>
    <cfset stampRangesChanged(theId)>
    <cfset aliasApplyId = theId>
    <cfinclude template="./inc/alias_apply_consumers.cfm">
    <cfset session.alias_apply_results = aliasApplyResults>
  </cfif>
  <cfset session.alias_bad_detail = badDetail>
  <cfif badCount GT 0>
    <cfset session.m = 67>
  <cfelse>
    <cfset session.m = 68>
  </cfif>
  <cflocation url="view_network_aliases.cfm?alias=#theId#" addtoken="no">
</cfif>

<!--- ---- include or exclude one range ---- --->
<cfif action is "toggle_entry">
  <cfset theEntryId = form.entry_id>
  <cfset theId = form.alias_id>
  <cfif NOT IsNumeric(theEntryId) OR NOT IsNumeric(theId)>
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>

  <!--- Flip it, scoped to the alias so an id from another alias cannot be
       toggled by a hand-made POST, and to resolved rows because a manual one is
       deleted rather than excluded. The checkbox is not rendered on manual rows,
       so reaching here with one means a hand-made POST. --->
  <cfquery name="toggle_one_entry" datasource="hermes">
    UPDATE network_alias_entries
       SET included = CASE WHEN included = 1 THEN 0 ELSE 1 END
     WHERE id = <cfqueryparam value="#theEntryId#" cfsqltype="cf_sql_integer">
       AND alias_id = <cfqueryparam value="#theId#" cfsqltype="cf_sql_integer">
       AND origin <> 'manual'
  </cfquery>

  <!--- Same consequence as adding or removing a range: what the alias means
       changed, so the consumers that reference it are regenerated. --->
  <cfset stampRangesChanged(theId)>
  <cfset aliasApplyId = theId>
  <cfinclude template="./inc/alias_apply_consumers.cfm">
  <cfset session.alias_apply_results = aliasApplyResults>
  <cfset session.m = 75>
  <cflocation url="view_network_aliases.cfm?alias=#theId#" addtoken="no">
</cfif>

<!--- ---- remove one range ---- --->
<cfif action is "delete_entry">
  <cfset theEntryId = form.entry_id>
  <cfset theId = form.alias_id>
  <cfif NOT IsNumeric(theEntryId) OR NOT IsNumeric(theId)>
    <cfset session.m = 60>
    <cflocation url="view_network_aliases.cfm" addtoken="no">
  </cfif>
  <!--- The button is hidden on resolved rows, so reaching here with one means a
       hand-made POST. Refuse rather than do something that undoes itself. --->
  <cfquery name="check_entry_origin" datasource="hermes">
    SELECT origin FROM network_alias_entries
    WHERE id = <cfqueryparam value="#theEntryId#" cfsqltype="cf_sql_integer">
  </cfquery>
  <cfif check_entry_origin.recordcount IS 0 OR check_entry_origin.origin is not "manual">
    <cfset session.m = 74>
    <cflocation url="view_network_aliases.cfm?alias=#theId#" addtoken="no">
  </cfif>

  <cfquery name="delete_one_entry" datasource="hermes">
    DELETE FROM network_alias_entries
    WHERE id = <cfqueryparam value="#theEntryId#" cfsqltype="cf_sql_integer">
      AND origin = 'manual'
  </cfquery>
  <cfset stampRangesChanged(theId)>
  <cfset aliasApplyId = theId>
  <cfinclude template="./inc/alias_apply_consumers.cfm">
  <cfset session.alias_apply_results = aliasApplyResults>
  <cfset session.m = 69>
  <cflocation url="view_network_aliases.cfm?alias=#theId#" addtoken="no">
</cfif>

<cfinclude template="./inc/get_network_aliases.cfm">

<!--- ==================================================================
      ALERTS
      ================================================================== --->
<cfif m is "76">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> Oops!</h4>
    <cfoutput>The Name (up to 128 characters) and Description (up to 255 characters) cannot contain line breaks or any of these characters: #EncodeForHTML(unsafeTextShown)#. Nothing was changed.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "77">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> Oops!</h4>
    <cfoutput>The SPF hostname must be a host name (letters, digits, hyphens, underscores and dots), for example <strong>_spf.google.com</strong>. Nothing was changed.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "60">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> Oops!</h4>
    <cfoutput>That request was missing something required. Nothing was changed.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "61">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> Oops!</h4>
    <cfoutput>An SPF alias needs a hostname to resolve, for example <strong>_spf.google.com</strong>.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "62">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> Oops!</h4>
    <cfoutput>An alias with that name already exists. Names are how other parts of the system refer to an alias, so they have to be unique.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "63">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    <cfoutput>Alias created.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "64">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    <cfoutput>Alias updated.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "75">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Range updated</h4>
    <cfoutput>An excluded range stays listed here and is left out of the configuration files. A resolve will not switch it back on.</cfoutput>
    <cfinclude template="./inc/alias_apply_nudge.cfm">
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "74">
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-exclamation-triangle"></i> Cannot remove a resolved range</h4>
    <cfoutput>That range comes from the alias source, so the next resolve would put it straight back. Change the source record, or disable the alias if you do not want any of its ranges.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "72">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> In use</h4>
    <cfoutput>That alias cannot be disabled while it is referenced. Disabling it would quietly drop its ranges from every page that uses it, the next time each of those configuration files is written. Remove the references first; the <strong>Used by</strong> column shows where they are.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "73">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> In use</h4>
    <cfoutput>That alias cannot be renamed while it is referenced. References are stored by name, so renaming would leave them pointing at an alias that no longer exists. Remove the references, rename, then add them back; the <strong>Used by</strong> column shows where they are.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "65">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> In use</h4>
    <cfoutput>That alias is referenced elsewhere in the system and cannot be deleted until those references are removed.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "66">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    <cfoutput>Alias deleted.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "67">
  <div class="alert alert-warning alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-exclamation-triangle"></i> Some entries were skipped</h4>
    <cfoutput>Valid ranges were added. These were skipped:</cfoutput>
    <div class="mt-2 small"><cfoutput>#session.alias_bad_detail#</cfoutput></div>
    <p class="mb-0 mt-2"><small class="text-muted">
      A range with host bits set, such as a /23 starting on an odd third octet, makes
      Postfix reject the whole lookup table rather than just that line, so these are
      refused rather than stored.
    </small></p>
    <cfset session.alias_bad_detail = "">

  <cfinclude template="./inc/alias_apply_nudge.cfm">
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "68">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    <cfoutput>Ranges added.</cfoutput>

  <cfinclude template="./inc/alias_apply_nudge.cfm">
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "69">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Success!</h4>
    <cfoutput>Range removed.</cfoutput>

  <cfinclude template="./inc/alias_apply_nudge.cfm">
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "70">
  <div class="alert alert-danger alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-ban"></i> Resolve failed</h4>
    <cfoutput>The resolver could not be reached. Existing ranges were left untouched. Check the per-alias status below.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<cfif m is "71">
  <div class="alert alert-success alert-dismissible">
    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-hidden="true"></button>
    <h4><i class="icon fa fa-check"></i> Done</h4>
    <cfoutput>Resolve finished. The status column below shows the result for each alias.</cfoutput>
  </div>
  <cfset session.m = 0>
</cfif>

<!--- ==================================================================
      WHAT THIS PAGE IS, STATED ON THE PAGE
      ================================================================== --->
<div class="callout callout-info">
  <h5><i class="fas fa-info-circle"></i> What this page is for</h5>
  <p>
    Cloud mail providers publish the IP ranges their servers send from, and those ranges
    change. A range pasted in by hand goes stale silently: mail starts failing and the
    cause is not obvious.
  </p>
  <p>
    An alias is a named set of ranges that keeps itself current. Point it at a provider's
    published SPF record and it re-resolves on a schedule and emails you when the ranges
    move. <strong>Google Workspace</strong> and <strong>Microsoft 365</strong> are
    pre-loaded and switched off; enable one and its ranges are fetched straight away.
  </p>
  <p>
    Three pages can use an alias instead of pasted ranges. Add it once on the page that
    needs it and there is nothing to retype when the provider changes:
  </p>
  <ul>
    <li>
      <strong><a href="view_relay_networks.cfm">Email Relay / Relay Networks</a></strong>
      for which networks may relay through this gateway.
    </li>
    <li>
      <strong><a href="view_network_block_allow.cfm">System / Network Block-Allow</a></strong>
      to allow a provider past the RBL checks, or to block one outright.
    </li>
    <li>
      <strong><a href="view_intrusion_prevention.cfm">System / Intrusion Prevention</a></strong>
      to keep fail2ban from ever banning a provider's sending ranges.
    </li>
  </ul>
  <p class="mb-0">
    The <strong>Used by</strong> column shows where each alias is referenced. When an
    alias's ranges change, those pages are regenerated for you, so the ranges in use stay
    the ones shown here without anyone retyping them. If one of them fails to regenerate
    it is listed below as not applied, and stays listed until it succeeds. The alias name
    itself is never written to a configuration file; it is replaced with the current
    ranges each time the file is generated.
  </p>
</div>

<!--- ==================================================================
      NOT APPLIED YET

      The persistent half of the change signal. The resolver's email is a
      one-shot and the inline message after a hand edit is gone on the next page
      load; this stays up until every consumer has actually rendered the current
      ranges, which is the property that matters when nothing applies itself.

      Per consumer, so applying on one page clears that page and leaves the
      others standing rather than clearing all three at once.
      ================================================================== --->
<cfif StructCount(aliasPending) GT 0>
  <div class="callout callout-warning">
    <h5><i class="fas fa-exclamation-triangle"></i> Ranges changed and have not been applied</h5>
    <p>
      These pages should have been regenerated automatically when the ranges changed
      and were not, so what they have is out of date. Open each one and use its own
      Apply. Check the system log if it keeps coming back.
    </p>
    <cfoutput>
      <cfloop collection="#aliasPending#" item="onePendingName">
        <p class="mb-1">
          <strong>#EncodeForHTML(onePendingName)#</strong>
          <cfif IsDate(aliasPending[onePendingName].changed)>
            <small class="text-muted">changed #DateFormat(aliasPending[onePendingName].changed, "yyyy-mm-dd")# #TimeFormat(aliasPending[onePendingName].changed, "HH:mm")#</small>
          </cfif>
        </p>
        <ul class="mb-2">
          <cfloop array="#aliasPending[onePendingName].pages#" index="onePendingPage">
            <li><a href="#onePendingPage.page#">#EncodeForHTML(onePendingPage.text)#</a></li>
          </cfloop>
        </ul>
      </cfloop>
    </cfoutput>
    <p class="mb-0">
      <small class="text-muted">
        A page drops off this list once its configuration has been regenerated with
        the current ranges.
      </small>
    </p>
  </div>
</cfif>

<div class="card card-primary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-network-wired"></i> Aliases</h3>
    <div class="card-tools">
      <button type="button" class="btn btn-secondary btn-sm" onclick="resolveAll(this)">
        <i class="fas fa-sync"></i> Resolve All
      </button>
      <button type="button" class="btn btn-primary btn-sm" data-bs-toggle="modal" data-bs-target="#addAliasModal">
        <i class="fas fa-plus"></i> Add Alias
      </button>
    </div>
  </div>
  <div class="card-body">
    <table id="aliasTable" class="table table-bordered table-striped" style="width:100%">
      <thead>
        <tr>
          <th>Name</th>
          <th>Type</th>
          <th>Source</th>
          <th>Ranges</th>
          <th>Last resolved</th>
          <th>Status</th>
          <th>Used by</th>
          <th>Actions</th>
        </tr>
      </thead>
      <tbody>
      <cfoutput query="get_aliases">
        <tr>
          <td>
            <strong>#EncodeForHTML(name)#</strong>
            <cfif NOT enabled><span class="badge bg-secondary ms-1">disabled</span></cfif>
            <cfif Len(Trim(description))>
              <br><small class="text-muted">#EncodeForHTML(description)#</small>
            </cfif>
          </td>
          <td>
            <cfif source_type is "spf">
              <span class="badge bg-info">SPF</span>
            <cfelse>
              <span class="badge bg-secondary">Static</span>
            </cfif>
          </td>
          <td>
            <cfif Len(Trim(source_value))>
              <code>#EncodeForHTML(source_value)#</code>
            <cfelse>
              <span class="text-muted">hand-entered</span>
            </cfif>
          </td>
          <td>
            #usable_count# in use
            <cfif excluded_count GT 0>
              <br><small class="text-muted">#excluded_count# excluded</small>
            </cfif>
            <!--- Whatever is left over is filtered by the address-family policy,
                 since that is the only other thing v_alias_ranges filters on. --->
            <cfset familyFiltered = stored_count - usable_count - excluded_count>
            <cfif familyFiltered GT 0>
              <br><small class="text-muted">#familyFiltered# IPv6, not rendered while IPv6 is disabled</small>
            </cfif>
          </td>
          <td>
            <cfif IsDate(last_resolved)>
              #DateFormat(last_resolved, "yyyy-mm-dd")# #TimeFormat(last_resolved, "HH:mm")#
            <cfelse>
              <span class="text-muted">never</span>
            </cfif>
          </td>
          <td>
            <cfif last_status is "ok">
              <span class="badge bg-success">ok</span>
            <cfelseif Len(Trim(last_status))>
              <span class="badge bg-danger" title="#EncodeForHTMLAttribute(last_message)#">#EncodeForHTML(last_status)#</span>
            <cfelse>
              <span class="text-muted">-</span>
            </cfif>
          </td>
          <td>
            <cfif StructKeyExists(aliasConsumerList, name)>
              <cfloop array="#aliasConsumerList[name]#" index="oneConsumer">
                <a href="#oneConsumer.page#" class="badge bg-dark text-decoration-none me-1"
                   title="Apply here after the ranges change">#EncodeForHTML(oneConsumer.text)#</a>
              </cfloop>
            <cfelse>
              <span class="text-muted">not used</span>
            </cfif>
          </td>
          <td>
            <!--- No <form> in this cell. A form carries its own line-height, so its box
                 is taller than the button inside it and that button sits proud of its
                 siblings however the cell is laid out. Every button here is a plain
                 sibling calling JS, which posts a single hidden form below the table.
                 Same pattern as deleteSingle() on Relay Networks. --->
            <span class="text-nowrap">
              <a href="view_network_aliases.cfm?alias=#id#" class="btn btn-info btn-sm" title="View ranges">
                <i class="fas fa-list"></i>
              </a>
              <cfif source_type is "spf" AND enabled>
                <button type="button" class="btn btn-secondary btn-sm" title="Resolve this alias now"
                        onclick="resolveOne(#id#)">
                  <i class="fas fa-sync"></i>
                </button>
              </cfif>
              <button type="button" class="btn btn-warning btn-sm"
                      onclick="openEditAlias(#id#, '#encodeForJavaScript(name)#', '#encodeForJavaScript(description)#', '#encodeForJavaScript(source_type)#', '#encodeForJavaScript(source_value)#', #enabled#)"
                      title="Edit">
                <i class="fas fa-edit"></i>
              </button>
              <button type="button" class="btn btn-danger btn-sm"
                      onclick="openDeleteAlias(#id#, '#encodeForJavaScript(name)#')"
                      title="Delete">
                <i class="fas fa-trash"></i>
              </button>
            </span>
          </td>
        </tr>
      </cfoutput>
      </tbody>
    </table>
  </div>
</div>

<!--- ==================================================================
      RANGES FOR THE OPENED ALIAS
      ================================================================== --->
<cfif IsDefined("get_detail_alias") AND get_detail_alias.recordcount GT 0>
<cfoutput query="get_detail_alias">
<div class="card card-secondary card-outline mb-4">
  <div class="card-header">
    <h3 class="card-title"><i class="fas fa-list"></i> Ranges in #EncodeForHTML(name)#</h3>
    <div class="card-tools">
      <a href="view_network_aliases.cfm" class="btn btn-secondary btn-sm"><i class="fas fa-times"></i> Close</a>
    </div>
  </div>
  <div class="card-body">
    <cfif source_type is "spf">
      <cfif NOT enabled>
        <div class="callout callout-warning">
          <p class="mb-0">
            This alias is <strong>disabled</strong>, so it is not being resolved. Edit it and
            tick Enabled to have <code>#EncodeForHTML(source_value)#</code> re-resolved on
            schedule.
          </p>
        </div>
      <cfelseif NOT IsDate(last_resolved)>
        <div class="callout callout-warning">
          <p class="mb-0">
            Resolves from <code>#EncodeForHTML(source_value)#</code>, but has not run yet.
            The scheduled job runs nightly at 03:30. Any ranges listed below were entered
            by hand.
          </p>
        </div>
      <cfelseif last_status is "ok">
        <div class="callout callout-success">
          <p class="mb-0">
            Resolved from <code>#EncodeForHTML(source_value)#</code> on
            <strong>#DateFormat(last_resolved, "yyyy-mm-dd")# #TimeFormat(last_resolved, "HH:mm")#</strong>.
            Re-resolves nightly at 03:30; you are emailed if the ranges change.
          </p>
        </div>
      <cfelse>
        <div class="callout callout-danger">
          <p class="mb-0">
            <strong>Last resolve failed</strong>
            (#DateFormat(last_resolved, "yyyy-mm-dd")# #TimeFormat(last_resolved, "HH:mm")#):
            #EncodeForHTML(last_message)#
          </p>
          <p class="mb-0 mt-2">
            The ranges below are the ones from the last successful resolve and were left in
            place deliberately. A failed lookup never empties the list.
          </p>
        </div>
      </cfif>
    </cfif>

    <form action="view_network_aliases.cfm" method="post" class="mb-3">
      <input type="hidden" name="action" value="add_entries">
      <input type="hidden" name="alias_id" value="#id#">
      <div class="mb-2">
        <label for="entries" class="form-label">Add ranges, one per line</label>
        <textarea class="form-control" id="entries" name="entries" rows="3"
                  placeholder="209.85.128.0/17"></textarea>
        <div class="form-text">
          CIDR notation. Anything that is not a valid range is skipped rather than stored,
          because a malformed line in a Postfix lookup file never matches and never complains.
        </div>
      </div>
      <button type="submit" class="btn btn-primary btn-sm"><i class="fas fa-plus"></i> Add</button>
    </form>

    <table class="table table-sm table-bordered">
      <thead>
        <tr><th>Include</th><th>Range</th><th>Family</th><th>Origin</th><th>Last seen</th><th></th></tr>
      </thead>
      <tbody>
      <cfloop query="get_alias_entries">
        <tr<cfif NOT get_alias_entries.included> class="table-secondary"</cfif>>
          <td>
            <!--- One control per row, decided by origin.

                 RESOLVED: a checkbox, because delete does not work. The resolver
                 re-inserts everything the source publishes, so a deleted range
                 returns on the next run. Unchecking leaves the row visible and
                 greyed, and survives re-resolve.

                 MANUAL: nothing here, a delete button in the last column. The
                 operator typed it and no source will bring it back, so excluding
                 and deleting are the same act and offering both is noise.

                 detail_alias_id, not #id#: inside this cfloop an unqualified id
                 resolves against get_alias_entries, so #id# would be the ENTRY's
                 id, not the alias's. --->
            <cfif get_alias_entries.origin is not "manual">
              <input type="checkbox" class="form-check-input"
                     <cfif get_alias_entries.included>checked</cfif>
                     title="Include this range in the configuration files"
                     onchange="toggleEntry(#get_alias_entries.id#, #detail_alias_id#)">
            <cfelse>
              <span class="text-muted">N/A</span>
            </cfif>
          </td>
          <td><code>#EncodeForHTML(get_alias_entries.cidr)#</code></td>
          <td>
            <cfif get_alias_entries.family is "ip6">
              <span class="badge bg-secondary" title="Stored, but filtered out while IPv6 is disabled in the mail containers">IPv6</span>
            <cfelse>
              <span class="badge bg-primary">IPv4</span>
            </cfif>
          </td>
          <td>#EncodeForHTML(get_alias_entries.origin)#</td>
          <td>
            <cfif IsDate(get_alias_entries.last_seen)>
              #DateFormat(get_alias_entries.last_seen, "yyyy-mm-dd")#
            <cfelse>
              <span class="text-muted">-</span>
            </cfif>
          </td>
          <td>
            <!--- Only a manual range can be removed. A resolved one is owned by
                 the source record: deleting it regenerates every consumer, then
                 the next resolve re-inserts it, regenerates them all again and
                 mails to say the ranges changed. Two rounds of reloads to end
                 where it started. Change the source, or disable the alias. --->
            <cfif get_alias_entries.origin is "manual">
              <button type="button" class="btn btn-danger btn-sm" title="Remove this range"
                      onclick="deleteEntry(#get_alias_entries.id#, #detail_alias_id#)">
                <i class="fas fa-trash"></i>
              </button>
            <cfelse>
              <span class="text-muted" title="Comes from the alias source. Deleting it would only last until the next resolve.">
                <i class="fas fa-lock"></i>
              </span>
            </cfif>
          </td>
        </tr>
      </cfloop>
      <cfif get_alias_entries.recordcount is 0>
        <tr><td colspan="6" class="text-muted text-center">No ranges yet.</td></tr>
      </cfif>
      </tbody>
    </table>
  </div>
</div>
</cfoutput>
</cfif>

      </div>
    </div>
  </main>

<!--- main_footer.cfm closes the app-wrapper div itself; do not add another. --->
<cfinclude template="./inc/main_footer.cfm" />

<!--- ==================================================================
      MODALS
      ================================================================== --->
<!--- Hidden forms for the Resolve buttons, so neither the actions cell nor the card
     header holds a form. A form carries its own line-height and would render taller
     than the buttons beside it. --->
<form id="resolveOneForm" method="post" class="d-none">
  <input type="hidden" name="action" value="resolve_one">
  <input type="hidden" name="alias_id" id="resolveOneId">
</form>
<form id="resolveAllForm" method="post" class="d-none">
  <input type="hidden" name="action" value="resolve_now">
</form>
<form id="toggleEntryForm" action="view_network_aliases.cfm" method="post" class="d-none">
  <input type="hidden" name="action" value="toggle_entry">
  <input type="hidden" name="entry_id" id="toggleEntryId">
  <input type="hidden" name="alias_id" id="toggleEntryAliasId">
</form>

<form id="deleteEntryForm" action="view_network_aliases.cfm" method="post" class="d-none">
  <input type="hidden" name="action" value="delete_entry">
  <input type="hidden" name="entry_id" id="deleteEntryId">
  <input type="hidden" name="alias_id" id="deleteEntryAliasId">
</form>

<div class="modal fade" id="addAliasModal" tabindex="-1">
  <div class="modal-dialog">
    <form action="view_network_aliases.cfm" method="post">
      <div class="modal-content">
        <div class="modal-header">
          <h5 class="modal-title">Add Alias</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <input type="hidden" name="action" value="add_alias">
          <div class="mb-3">
            <label for="add_name" class="form-label">Name</label>
            <input type="text" class="form-control" id="add_name" name="alias_name" maxlength="128" required>
            <div class="form-text">How other parts of the system will refer to this set of ranges.</div>
          </div>
          <div class="mb-3">
            <label for="add_description" class="form-label">Description</label>
            <input type="text" class="form-control" id="add_description" name="alias_description" maxlength="255">
          </div>
          <div class="mb-3">
            <label for="add_source_type" class="form-label">Source</label>
            <select class="form-select" id="add_source_type" name="source_type" onchange="toggleSource('add')">
              <option value="spf">Resolved from an SPF record</option>
              <option value="static">Hand-entered list</option>
            </select>
          </div>
          <div class="mb-3" id="add_source_wrap">
            <label for="add_source_value" class="form-label">SPF hostname</label>
            <input type="text" class="form-control" id="add_source_value" name="source_value" maxlength="255"
                   placeholder="_spf.google.com">
            <div class="form-text">The DNS name holding the SPF record, not a domain name.</div>
          </div>
          <div class="form-check">
            <input class="form-check-input" type="checkbox" id="add_enabled" name="alias_enabled" value="1">
            <label class="form-check-label" for="add_enabled">Enabled</label>
          </div>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-primary">Add</button>
        </div>
      </div>
    </form>
  </div>
</div>

<div class="modal fade" id="editAliasModal" tabindex="-1">
  <div class="modal-dialog">
    <form action="view_network_aliases.cfm" method="post">
      <div class="modal-content">
        <div class="modal-header">
          <h5 class="modal-title">Edit Alias</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <input type="hidden" name="action" value="edit_alias">
          <input type="hidden" name="alias_id" id="edit_alias_id">
          <div class="mb-3">
            <label for="edit_name" class="form-label">Name</label>
            <input type="text" class="form-control" id="edit_name" name="alias_name" maxlength="128" required>
          </div>
          <div class="mb-3">
            <label for="edit_description" class="form-label">Description</label>
            <input type="text" class="form-control" id="edit_description" name="alias_description" maxlength="255">
          </div>
          <div class="mb-3">
            <label for="edit_source_type" class="form-label">Source</label>
            <select class="form-select" id="edit_source_type" name="source_type" onchange="toggleSource('edit')">
              <option value="spf">Resolved from an SPF record</option>
              <option value="static">Hand-entered list</option>
            </select>
          </div>
          <div class="mb-3" id="edit_source_wrap">
            <label for="edit_source_value" class="form-label">SPF hostname</label>
            <input type="text" class="form-control" id="edit_source_value" name="source_value" maxlength="255">
          </div>
          <div class="form-check">
            <input class="form-check-input" type="checkbox" id="edit_enabled" name="alias_enabled" value="1">
            <label class="form-check-label" for="edit_enabled">Enabled</label>
          </div>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-warning">Save</button>
        </div>
      </div>
    </form>
  </div>
</div>

<div class="modal fade" id="deleteAliasModal" tabindex="-1">
  <div class="modal-dialog">
    <form action="view_network_aliases.cfm" method="post">
      <div class="modal-content">
        <div class="modal-header">
          <h5 class="modal-title">Delete Alias</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <input type="hidden" name="action" value="delete_alias">
          <input type="hidden" name="alias_id" id="delete_alias_id">
          <p>Delete <strong id="delete_alias_name"></strong> and all of its ranges?</p>
          <p class="text-muted mb-0">An alias referenced elsewhere cannot be deleted until those references are removed.</p>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <button type="submit" class="btn btn-danger">Delete</button>
        </div>
      </div>
    </form>
  </div>
</div>

<script>
function toggleSource(which) {
  var type = document.getElementById(which + '_source_type').value;
  var wrap = document.getElementById(which + '_source_wrap');
  wrap.hidden = (type !== 'spf');
}

function resolveOne(id) {
  document.getElementById('resolveOneId').value = id;
  document.getElementById('resolveOneForm').submit();
}

function toggleEntry(entryId, aliasId) {
  document.getElementById('toggleEntryId').value = entryId;
  document.getElementById('toggleEntryAliasId').value = aliasId;
  document.getElementById('toggleEntryForm').submit();
}

function deleteEntry(entryId, aliasId) {
  document.getElementById('deleteEntryId').value = entryId;
  document.getElementById('deleteEntryAliasId').value = aliasId;
  document.getElementById('deleteEntryForm').submit();
}

function resolveAll(btn) {
  btn.disabled = true;
  btn.innerHTML = '<i class="fas fa-spinner fa-spin"></i> Resolving...';
  document.getElementById('resolveAllForm').submit();
}

function openEditAlias(id, name, description, sourceType, sourceValue, enabled) {
  document.getElementById('edit_alias_id').value = id;
  document.getElementById('edit_name').value = name;
  document.getElementById('edit_description').value = description;
  document.getElementById('edit_source_type').value = sourceType;
  document.getElementById('edit_source_value').value = sourceValue;
  document.getElementById('edit_enabled').checked = (enabled == 1);
  toggleSource('edit');
  new bootstrap.Modal(document.getElementById('editAliasModal')).show();
}

function openDeleteAlias(id, name) {
  document.getElementById('delete_alias_id').value = id;
  document.getElementById('delete_alias_name').textContent = name;
  new bootstrap.Modal(document.getElementById('deleteAliasModal')).show();
}

$(document).ready(function () {
  $('#aliasTable').DataTable({
    dom: 'Blfrtip',
    buttons: ['copy', 'csv', 'excel', 'pdf', 'print'],
    stateSave: true,
    lengthMenu: [[25, 50, 100, -1], ['25 rows', '50 rows', '100 rows', 'Show all']],
    order: [[0, 'asc']],
    columnDefs: [
      { orderable: false, targets: [7] },
      { searchable: false, targets: [7] }
    ]
  });
  toggleSource('add');
});
</script>

</body>

</html>
