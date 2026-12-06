<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.
--->

<!---
HEADLESS GLOBAL SIEVE REGENERATION (#424).

Rebuilds /mnt/data/sieve/global/before.sieve from the enabled global rules in
sieve_rules / sieve_rule_conditions / sieve_rule_actions and compiles it in
hermes_dovecot.

The admin UI regenerates the script on every rule save, but an upgrade that
changes rule rows in SQL (such as v261130 giving the System rule "Move spam to
Spam folder" its condition and action) has no admin action to trigger it, and
the System rule cannot be edited. The update orchestrator and the installer
call this page instead:
    docker exec hermes_commandbox curl -s http://localhost:8888/schedule/regen_sieve_global.cfm

Same pattern as regen_nginx_config.cfm: the generator uses only absolute paths
and datasource="hermes", so it runs outside the admin session.

Prints SIEVE_GLOBAL_REGEN_OK on success, or SIEVE_GLOBAL_REGEN_COMPILE_ERROR
with the compiler message if sievec rejected the script (the previous compiled
script stays in use).
--->

<cfsetting requesttimeout="120">

<cfinclude template="../admin/2/inc/generate_sieve_global.cfm">

<cfif IsDefined("request.sieveCompileError") AND request.sieveCompileError NEQ "">
    <cfoutput>SIEVE_GLOBAL_REGEN_COMPILE_ERROR: #EncodeForHTML(request.sieveCompileError)#</cfoutput>
<cfelse>
    <cfoutput>SIEVE_GLOBAL_REGEN_OK</cfoutput>
</cfif>
