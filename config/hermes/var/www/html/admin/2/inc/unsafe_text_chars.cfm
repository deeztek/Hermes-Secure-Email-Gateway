<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

CHARACTERS NOT ALLOWED IN NAME AND CONTACT FIELDS

Display names, first and last names, title, phone, mobile and department
end up in generated bash scripts (Nextcloud occ calls), LDIF files, HTML
pages and HTML e-mails. None of these characters has a use in a name or a
phone number, and each can break one of those places:

  < >        HTML
  "  `  $  \  shell (inside double quotes) and REReplace back-references
  control characters (line breaks, tabs, ...)   LDIF lines, shell lines

Apostrophes, ampersands, accents and other Unicode stay allowed
(O'Brien, Smith & Co, names with accented letters).

Sets:
  unsafeTextRegex : character class; REFind(unsafeTextRegex, x) GT 0 = refuse
  unsafeTextShown : the list as shown in error messages

Forms refuse the value. Script and LDIF writers strip the characters with
REReplace(x, unsafeTextRegex, "", "ALL"), which also covers names saved
before this check existed.
--->
<cfset unsafeTextRegex = "[<>""`$\\\x00-\x1F\x7F]">
<cfset unsafeTextShown = "< > "" ` $ \">
