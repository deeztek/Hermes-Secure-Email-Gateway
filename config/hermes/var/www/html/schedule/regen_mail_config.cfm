<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
HEADLESS MAIL CONFIGURATION REGENERATION (fresh install).

Runs the two generators that post_upgrade.cfm runs on every upgrade:

  - update_spamassassin_config_files.cfm: SpamAssassin local.cf, including the
    seeded Message Rules
  - generate_postfix_configuration.cfm: Postfix main.cf from the parameters
    table, plus the Amavis and body milter network lists, each starting with
    the Docker gateway exclusion

A fresh install never ran either of them: the seeded Message Rules stayed out
of local.cf until an admin pressed Apply, and the Docker gateway stayed a
trusted (relay) client until the first save that rewrote the Postfix
configuration. The installer calls this page once the app is up:
    docker exec hermes_commandbox curl -s http://localhost:8888/schedule/regen_mail_config.cfm

Each generator runs in its own thread for the reason given in
post_upgrade.cfm: their error paths end in cfabort, which cftry cannot catch,
and cfabort inside a thread ends only that thread.

Prints MAIL_CONFIG_REGEN_OK when both completed, otherwise
MAIL_CONFIG_REGEN_ERROR with the failed parts.
--->

<cfsetting requesttimeout="600">

<cfset regenRun = []>
<cfset regenErrors = []>

<!--- Amavis loads SpamAssassin rules only at start: restart the mail filter
     when local.cf changed. --->
<cfset saLocalCf = "/etc/spamassassin/local.cf">
<cfset saLocalCfBefore = "">
<cftry>
    <cfif FileExists(saLocalCf)>
        <cffile charset="utf-8" action="read" file="#saLocalCf#" variable="saLocalCfBefore">
    </cfif>
<cfcatch type="any"></cfcatch>
</cftry>

<cfloop array="#[
        {'name' = 'spamassassin-local-cf', 'tpl' = '../admin/2/inc/update_spamassassin_config_files.cfm'},
        {'name' = 'postfix-config',        'tpl' = '../admin/2/inc/generate_postfix_configuration.cfm'}
    ]#" index="regen">

    <cfset regenThread = "regen_" & Replace(CreateUUID(), "-", "", "ALL")>
    <cfthread action="run" name="#regenThread#" tpl="#regen.tpl#">
        <cftry>
            <cfinclude template="#attributes.tpl#">
            <cfset thread.ok = true>
        <cfcatch type="any">
            <cfset thread.err = cfcatch.message>
        </cfcatch>
        </cftry>
    </cfthread>
    <cfthread action="join" name="#regenThread#" timeout="300000">

    <cfset regenOutcome = cfthread[regenThread]>
    <cfif StructKeyExists(regenOutcome, "ok")>
        <cfset arrayAppend(regenRun, regen.name)>
    <cfelseif StructKeyExists(regenOutcome, "err")>
        <cfset arrayAppend(regenErrors, regen.name & ": " & regenOutcome.err)>
    <cfelse>
        <cfset arrayAppend(regenErrors, regen.name
            & ": aborted or timed out (thread status " & regenOutcome.status & ")")>
    </cfif>
</cfloop>

<cftry>
    <cfset saLocalCfAfter = "">
    <cfif FileExists(saLocalCf)>
        <cffile charset="utf-8" action="read" file="#saLocalCf#" variable="saLocalCfAfter">
    </cfif>
    <cfif arrayFind(regenRun, "spamassassin-local-cf") AND saLocalCfAfter NEQ "" AND Compare(saLocalCfAfter, saLocalCfBefore) NEQ 0>
        <cfexecute name="/usr/local/bin/docker"
            arguments="container restart hermes_mail_filter"
            variable="mfRestartOut" timeout="240" />
        <cfset arrayAppend(regenRun, "mail-filter-restart")>
    </cfif>
<cfcatch type="any">
    <cfset arrayAppend(regenErrors, "mail-filter-restart: " & cfcatch.message)>
</cfcatch>
</cftry>

<cflog file="hermes" type="information"
       text="regen_mail_config: ran [#ArrayToList(regenRun, ', ')#]; errors [#ArrayToList(regenErrors, ' | ')#]">

<cfif ArrayLen(regenErrors) EQ 0>
    <cfoutput>MAIL_CONFIG_REGEN_OK #EncodeForHTML(ArrayToList(regenRun, ", "))#</cfoutput>
<cfelse>
    <cfoutput>MAIL_CONFIG_REGEN_ERROR #EncodeForHTML(ArrayToList(regenErrors, " | "))#</cfoutput>
</cfif>
