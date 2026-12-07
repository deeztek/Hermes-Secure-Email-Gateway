<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

Mail Import page messages by number (session.m). Shared by view_mail_import.cfm
and the Test Connection endpoint (inc/mail_import_test.cfm).
--->
<cfset miMessages = {
  "1"  = "Import added. It starts within a minute.",
  "2"  = "Import queued. It starts within a minute.",
  "3"  = "Import stopped and the source password deleted. Mail already copied is kept.",
  "4"  = "Import removed. Mail already copied is kept.",
  "5"  = "Import saved. It starts within a minute."
}>
<cfset miErrors = {
  "10" = "Check the source host, port and encryption.",
  "11" = "Enter the source username and password.",
  "12" = "Check the import options. The timeout must be at least 30 seconds, the sync interval at least 15 minutes, and the Folder Prefix can only contain letters, numbers, dots, dashes, underscores and slashes.",
  "13" = "The target must be an active user mailbox.",
  "14" = "That mailbox already has an open import. Stop or delete it first.",
  "15" = "Enter a valid DAV URL starting with https:// (or http://), with no spaces.",
  "16" = "Calendars and contacts go into the mailbox's Nextcloud account, and Nextcloud is turned off for that mailbox. Turn it on under Mailboxes first, or untick Also import calendars and contacts.",
  "17" = "Enter the DAV Password, or leave DAV Username blank to use the source username and password.",
  "18" = "Exclude Folders can be at most 4000 characters, one folder per line, with no tabs or other control characters.",
  "20" = "Missing required form fields.",
  "21" = "Import not found.",
  "22" = "That import cannot be run. Finished and stopped imports no longer hold the source password, so use Edit to enter it again.",
  "23" = "Stop the import before deleting it.",
  "24" = "Stop the import before editing it."
}>
