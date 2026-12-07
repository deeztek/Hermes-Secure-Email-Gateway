<cfinclude template="cidr_validate.cfm">

<!---
Hermes Secure Email Gateway - Network Block/Allow Add Entries Action Handler
Parses multi-line textarea input, validates IPs/CIDR networks, inserts entries, and applies immediately.
Expects: form.entries, form.entry_action
Requires: get_network_block_allow.cfm, normalizeIP function, ipv4_pattern
--->

<cfset entries_added = 0>
<cfset entries_skipped = 0>
<cfset entry_errors = "">

<cfif NOT StructKeyExists(form, "entries") OR trim(form.entries) is "">
  <cfset session.m = 30>
  <cflocation url="view_network_block_allow.cfm" addtoken="no">
</cfif>

<cfset entryAction = "permit">
<cfif StructKeyExists(form, "entry_action") AND form.entry_action is "reject">
  <cfset entryAction = "reject">
</cfif>

<cfset entryText = Replace(form.entries, Chr(13) & Chr(10), Chr(10), "ALL")>
<cfset entryText = Replace(entryText, Chr(13), Chr(10), "ALL")>
<cfset lines = ListToArray(entryText, Chr(10))>

<cfinclude template="unsafe_text_chars.cfm">
<cfloop array="#lines#" index="line">
  <cfset line = trim(line)>
  <cfif line is ""><cfcontinue></cfif>

  <cfset firstSpace = Find(" ", line)>
  <cfif firstSpace GT 0>
    <cfset entryAddress = trim(Left(line, firstSpace - 1))>
    <cfset entryNote = trim(Mid(line, firstSpace + 1, Len(line)))>
  <cfelse>
    <cfset entryAddress = line>
    <cfset entryNote = line>
  </cfif>

  <!--- The note after the address is free text shown in the console --->
  <cfif REFind(unsafeTextRegex, entryNote) GT 0 OR Len(entryNote) GT 255>
    <cfset entries_skipped = entries_skipped + 1>
    <cfset entry_errors = entry_errors & "Note not allowed (more than 255 characters or one of " & encodeForHTML(unsafeTextShown) & "): " & encodeForHTML(entryAddress) & "<br>">
    <cfcontinue>
  </cfif>

  <cfset isNetwork = Find("/", entryAddress) GT 0>

  <cfif isNetwork>
    <cfset networkPart = ListFirst(entryAddress, "/")>
    <cfset cidrPart = ListLast(entryAddress, "/")>
    <cfif NOT REFind(ipv4_pattern, networkPart)>
      <cfset entries_skipped = entries_skipped + 1>
      <cfset entry_errors = entry_errors & "Invalid network: " & encodeForHTML(entryAddress) & "<br>">
      <cfcontinue>
    </cfif>
    <cfif NOT IsNumeric(cidrPart) OR cidrPart LT 1 OR cidrPart GT 32>
      <cfset entries_skipped = entries_skipped + 1>
      <cfset entry_errors = entry_errors & "Invalid CIDR: " & encodeForHTML(entryAddress) & "<br>">
      <cfcontinue>
    </cfif>

    <!--- Host bits. A skipped rule here is less severe than in mynetworks, but
         it is the same mistake and the same fix. See inc/cidr_validate.cfm. --->
    <cfset netCheck = cidrCheck(entryAddress)>
    <cfif NOT netCheck.ok>
      <cfset entries_skipped = entries_skipped + 1>
      <cfset entry_errors = entry_errors & encodeForHTML(entryAddress) & ": " & encodeForHTML(netCheck.error)>
      <cfif Len(netCheck.suggest)>
        <cfset entry_errors = entry_errors & ". Did you mean " & encodeForHTML(netCheck.suggest) & "?">
      </cfif>
      <cfset entry_errors = entry_errors & "<br>">
      <cfcontinue>
    </cfif>
    <cfset theEntry = normalizeIP(networkPart) & "/" & Int(cidrPart)>
  <cfelse>
    <cfif NOT REFind(ipv4_pattern, entryAddress)>
      <cfset entries_skipped = entries_skipped + 1>
      <cfset entry_errors = entry_errors & "Invalid IP: " & encodeForHTML(entryAddress) & "<br>">
      <cfcontinue>
    </cfif>
    <cfset theEntry = normalizeIP(entryAddress)>
  </cfif>

  <!--- Check for duplicates --->
  <cfquery name="checkDup" datasource="hermes">
    SELECT COUNT(*) as cnt FROM postscreen_access
    WHERE sender = <cfqueryparam value="#theEntry#" cfsqltype="cf_sql_varchar">
  </cfquery>
  <cfif checkDup.cnt GT 0>
    <cfset entries_skipped = entries_skipped + 1>
    <cfset entry_errors = entry_errors & "Duplicate: " & encodeForHTML(theEntry) & "<br>">
    <cfcontinue>
  </cfif>

  <cfquery datasource="hermes">
    INSERT INTO postscreen_access (sender, action, action2, applied, note)
    VALUES (
      <cfqueryparam value="#theEntry#" cfsqltype="cf_sql_varchar">,
      <cfqueryparam value="#entryAction#" cfsqltype="cf_sql_varchar">,
      'NONE', '1',
      <cfqueryparam value="#entryNote#" cfsqltype="cf_sql_varchar">
    )
  </cfquery>
  <cfset entries_added = entries_added + 1>
</cfloop>

<cfset session.entries_added = entries_added>
<cfset session.entries_skipped = entries_skipped>
<cfset session.entry_errors = entry_errors>

<cfif entries_added GT 0>
  <!--- Immediately generate and apply Postfix configuration --->
  <cftry>
    <cfinclude template="generate_postscreen_access.cfm">
    <cfset session.m = 1>
    <cfcatch type="any">
      <cfset session.m = 4>
    </cfcatch>
  </cftry>
<cfelseif entries_skipped GT 0>
  <!--- Nothing was added and the generator was not run, so this must not report
       success or claim the configuration was applied. It used to set the same
       code as the success path, which produced a green "0 entries added and
       Postfix configuration applied" next to the list of what was rejected. --->
  <cfset session.m = 35>
<cfelse>
  <cfset session.m = 30>
</cfif>

<cflocation url="view_network_block_allow.cfm" addtoken="no">
