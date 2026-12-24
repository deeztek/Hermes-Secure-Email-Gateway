<!---
SETUP DEVICES - OUTLOOK: CALDAV SYNCHRONIZER PROFILES FILE (#417 phase 2)

Builds the text of a CalDAV Synchronizer "Import profiles" file (.cdsp): one
profile per row of Step 3. The format is the add-in's XML-serialized
ArrayOfOptions (CalDavSynchronizer/Contracts/Options.cs), element order as
declared there; fixed values are the ones the add-in's Nextcloud profile type
writes for a new profile.

No password: UseAccountPassword=true makes the add-in use the Outlook IMAP
account's saved password (the same app password), and Salt/ProtectedPassword
are then not part of the format.

Folders: on import the add-in looks a folder up by NAME across all of
Outlook's data files, first match wins; a name it cannot find leaves the
folder empty for the user to pick. So the main rows use Outlook's own IMAP
folder names, and every other row gets a folder name that is unique across
calendars, task lists and address books. Step 3 shows the name to type;
Outlook adds " (This computer only)" to a folder made inside an IMAP
account, so the file asks for the name with that suffix.

Time zone: the event mapping needs the PC's IANA zone; the page substitutes
HERMES_EVENT_TZ with the browser's zone when the file is downloaded.

Inputs:  calendars, addressbooks (from dav_import.php list),
         davBaseUrl, session.email
Outputs: cdspXml (ASCII text, CRLF), outlookFolders (array of
         {key, folder, isMain} in Step 3 order)
--->

<cfset cdspNl = Chr(13) & Chr(10)>
<cfset cdspUser = session.email>

<!--- Path segment as Nextcloud prints it, percent-encoding anything outside
     a conservative set. --->
<cfset cdspSeg = function(s) {
    var out = "";
    for (var i = 1; i LTE Len(s); i++) {
        var ch = Mid(s, i, 1);
        out &= REFind("[A-Za-z0-9._@+~-]", ch) ? ch : URLEncodedFormat(ch);
    }
    return out;
}>

<!--- Rows in Step 3 order: calendar, tasks (per calendar), then address books. --->
<cfset cdspRows = []>
<cfloop array="#calendars#" index="c">
    <cfset isMainCal = (c.uri EQ "personal" AND NOT c.shared)>
    <cfif c.events>
        <cfset ArrayAppend(cdspRows, {"kind": "event", "name": c.name, "isMain": isMainCal, "readOnly": c.readOnly,
            "url": davBaseUrl & "calendars/" & cdspSeg(cdspUser) & "/" & cdspSeg(c.uri) & "/",
            "mainFolder": "Calendar (This computer only)", "key": "event|" & c.uri})>
    </cfif>
    <cfif c.tasks>
        <cfset ArrayAppend(cdspRows, {"kind": "task", "name": c.name, "isMain": isMainCal, "readOnly": c.readOnly,
            "url": davBaseUrl & "calendars/" & cdspSeg(cdspUser) & "/" & cdspSeg(c.uri) & "/",
            "mainFolder": "Tasks (This computer only)", "key": "task|" & c.uri})>
    </cfif>
</cfloop>
<cfloop array="#addressbooks#" index="b">
    <cfset ArrayAppend(cdspRows, {"kind": "contact", "name": b.name, "isMain": (b.uri EQ "contacts" AND NOT b.shared), "readOnly": b.readOnly,
        "url": davBaseUrl & "addressbooks/users/" & cdspSeg(cdspUser) & "/" & cdspSeg(b.uri) & "/",
        "mainFolder": "Contacts (This computer only)", "key": "contact|" & b.uri})>
</cfloop>

<!--- Folder names: main rows use Outlook's own folder; others are named after
     the item, made unique (case-insensitively, as Outlook compares) by adding
     the kind and then a number. --->
<cfset kindLabel = {"event": "Calendar", "task": "Tasks", "contact": "Contacts"}>
<cfset usedNames = {}>
<cfloop array="#cdspRows#" index="r">
    <cfif r.isMain>
        <cfset r.folder = r.mainFolder>
        <cfset usedNames[LCase(r.folder)] = true>
    </cfif>
</cfloop>
<cfloop array="#cdspRows#" index="r">
    <cfif NOT r.isMain>
        <!--- Outlook folder names cannot contain backslash; keep them short. --->
        <cfset base = Left(Trim(REReplace(r.name, "[\\/\x00-\x1F]+", " ", "all")), 80)>
        <cfif base EQ ""><cfset base = kindLabel[r.kind]></cfif>
        <cfset candidate = base>
        <cfif StructKeyExists(usedNames, LCase(candidate))>
            <cfset candidate = base & " (" & kindLabel[r.kind] & ")">
        </cfif>
        <cfset n = 2>
        <cfloop condition="StructKeyExists(usedNames, LCase(candidate))">
            <cfset candidate = base & " (" & kindLabel[r.kind] & " " & n & ")">
            <cfset n = n + 1>
        </cfloop>
        <cfset r.folder = candidate>
        <cfset usedNames[LCase(candidate)] = true>
    </cfif>
</cfloop>

<cfset outlookFolders = {}>
<cfloop array="#cdspRows#" index="r">
    <cfset outlookFolders[r.key] = {"folder": r.folder, "isMain": r.isMain}>
</cfloop>

<!--- XML text. encodeForXML writes anything outside letters and digits as a
     character reference, so the file stays ASCII whatever the names hold. --->
<cfset x = function(s) { return encodeForXML(s); }>
<cfset UUID = CreateObject("java", "java.util.UUID")>

<cfset cdspXml = '<?xml version="1.0" encoding="utf-16"?>' & cdspNl
    & '<ArrayOfOptions xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">' & cdspNl>

<cfloop array="#cdspRows#" index="r">
    <cfset profileName = "Hermes: " & r.name & " (" & kindLabel[r.kind] & ")">
    <cfset mode = r.readOnly ? "MergeServerIntoOutlook" : "MergeInBothDirections">
    <cfset p = []>
    <cfset ArrayAppend(p, "  <Options>")>
    <cfset ArrayAppend(p, "    <Inactive>false</Inactive>")>
    <cfset ArrayAppend(p, "    <Name>" & x(profileName) & "</Name>")>
    <cfset ArrayAppend(p, "    <Id>" & UUID.randomUUID().toString() & "</Id>")>
    <!--- A folder the user creates inside the IMAP account's Calendar,
         Contacts or Tasks is local-only too, and Outlook names it
         "<typed name> (This computer only)"; the add-in matches that name. --->
    <cfset fileFolder = r.isMain ? r.folder : r.folder & " (This computer only)">
    <cfset ArrayAppend(p, "    <OutlookFolderEntryId>" & x(fileFolder) & "</OutlookFolderEntryId>")>
    <cfset ArrayAppend(p, "    <OutlookFolderAccountName>" & x(cdspUser) & "</OutlookFolderAccountName>")>
    <cfset ArrayAppend(p, "    <IgnoreSynchronizationTimeRange>" & (r.kind EQ "event" ? "false" : "true") & "</IgnoreSynchronizationTimeRange>")>
    <cfset ArrayAppend(p, "    <DaysToSynchronizeInThePast>60</DaysToSynchronizeInThePast>")>
    <cfset ArrayAppend(p, "    <DaysToSynchronizeInTheFuture>365</DaysToSynchronizeInTheFuture>")>
    <cfset ArrayAppend(p, "    <SynchronizationMode>" & mode & "</SynchronizationMode>")>
    <cfset ArrayAppend(p, "    <ConflictResolution>Automatic</ConflictResolution>")>
    <cfset ArrayAppend(p, "    <CalenderUrl>" & x(r.url) & "</CalenderUrl>")>
    <cfset ArrayAppend(p, "    <EmailAddress>" & x(cdspUser) & "</EmailAddress>")>
    <cfset ArrayAppend(p, "    <UserName>" & x(cdspUser) & "</UserName>")>
    <cfset ArrayAppend(p, "    <SynchronizationIntervalInMinutes>30</SynchronizationIntervalInMinutes>")>
    <cfset ArrayAppend(p, "    <UseWebDavCollectionSync>false</UseWebDavCollectionSync>")>
    <cfset ArrayAppend(p, "    <UseAccountPassword>true</UseAccountPassword>")>
    <cfset ArrayAppend(p, "    <ServerAdapterType>Default</ServerAdapterType>")>
    <cfset ArrayAppend(p, "    <CloseAfterEachRequest>false</CloseAfterEachRequest>")>
    <cfset ArrayAppend(p, "    <PreemptiveAuthentication>true</PreemptiveAuthentication>")>
    <cfset ArrayAppend(p, "    <ForceBasicAuthentication>true</ForceBasicAuthentication>")>
    <cfset ArrayAppend(p, "    <EnableChangeTriggeredSynchronization>true</EnableChangeTriggeredSynchronization>")>
    <cfset ArrayAppend(p, "    <IsChunkedSynchronizationEnabled>true</IsChunkedSynchronizationEnabled>")>
    <cfset ArrayAppend(p, "    <ChunkSize>100</ChunkSize>")>
    <cfset ArrayAppend(p, "    <ProxyOptions>")>
    <cfset ArrayAppend(p, "      <ProxyUseDefault>true</ProxyUseDefault>")>
    <cfset ArrayAppend(p, "      <ProxyUseManual>false</ProxyUseManual>")>
    <cfset ArrayAppend(p, "    </ProxyOptions>")>
    <cfif r.kind EQ "event">
        <cfset ArrayAppend(p, '    <MappingConfiguration xsi:type="EventMappingConfiguration">')>
        <cfset ArrayAppend(p, "      <MapReminder>JustUpcoming</MapReminder>")>
        <cfset ArrayAppend(p, "      <MapSensitivityPrivateToClassConfidential>false</MapSensitivityPrivateToClassConfidential>")>
        <cfset ArrayAppend(p, "      <MapClassConfidentialToSensitivityPrivate>false</MapClassConfidentialToSensitivityPrivate>")>
        <cfset ArrayAppend(p, "      <MapClassPublicToSensitivityPrivate>false</MapClassPublicToSensitivityPrivate>")>
        <cfset ArrayAppend(p, "      <MapSensitivityPublicToDefault>false</MapSensitivityPublicToDefault>")>
        <cfset ArrayAppend(p, "      <MapAttendees>true</MapAttendees>")>
        <cfset ArrayAppend(p, "      <ScheduleAgentClient>true</ScheduleAgentClient>")>
        <cfset ArrayAppend(p, "      <SendNoAppointmentNotifications>false</SendNoAppointmentNotifications>")>
        <cfset ArrayAppend(p, "      <OrganizerAsDelegate>false</OrganizerAsDelegate>")>
        <cfset ArrayAppend(p, "      <MapBody>true</MapBody>")>
        <cfset ArrayAppend(p, "      <MapRtfBodyToXAltDesc>false</MapRtfBodyToXAltDesc>")>
        <cfset ArrayAppend(p, "      <MapXAltDescToRtfBody>false</MapXAltDescToRtfBody>")>
        <cfset ArrayAppend(p, "      <CreateEventsInUTC>false</CreateEventsInUTC>")>
        <cfset ArrayAppend(p, "      <UseIanaTz>false</UseIanaTz>")>
        <cfset ArrayAppend(p, "      <EventTz>HERMES_EVENT_TZ</EventTz>")>
        <cfset ArrayAppend(p, "      <IncludeHistoricalData>false</IncludeHistoricalData>")>
        <cfset ArrayAppend(p, "      <UseGlobalAppointmentID>false</UseGlobalAppointmentID>")>
        <cfset ArrayAppend(p, "      <IncludeEmptyEventCategoryFilter>false</IncludeEmptyEventCategoryFilter>")>
        <cfset ArrayAppend(p, "      <InvertEventCategoryFilter>false</InvertEventCategoryFilter>")>
        <cfset ArrayAppend(p, "      <IsCategoryFilterSticky>false</IsCategoryFilterSticky>")>
        <cfset ArrayAppend(p, "      <CleanupDuplicateEvents>false</CleanupDuplicateEvents>")>
        <cfset ArrayAppend(p, "      <MapCustomProperties>false</MapCustomProperties>")>
        <cfset ArrayAppend(p, "      <MapEventColorToCategory>false</MapEventColorToCategory>")>
        <cfset ArrayAppend(p, "      <UserDefinedCustomPropertyMappings />")>
        <cfset ArrayAppend(p, "    </MappingConfiguration>")>
    <cfelseif r.kind EQ "task">
        <cfset ArrayAppend(p, '    <MappingConfiguration xsi:type="TaskMappingConfiguration">')>
        <cfset ArrayAppend(p, "      <MapReminder>JustUpcoming</MapReminder>")>
        <cfset ArrayAppend(p, "      <MapReminderAsDateTime>false</MapReminderAsDateTime>")>
        <cfset ArrayAppend(p, "      <MapPriority>true</MapPriority>")>
        <cfset ArrayAppend(p, "      <MapBody>true</MapBody>")>
        <cfset ArrayAppend(p, "      <MapRecurringTasks>true</MapRecurringTasks>")>
        <cfset ArrayAppend(p, "      <MapStartAndDueAsFloating>false</MapStartAndDueAsFloating>")>
        <cfset ArrayAppend(p, "      <IsCategoryFilterSticky>false</IsCategoryFilterSticky>")>
        <cfset ArrayAppend(p, "      <IncludeEmptyTaskCategoryFilter>false</IncludeEmptyTaskCategoryFilter>")>
        <cfset ArrayAppend(p, "      <InvertTaskCategoryFilter>false</InvertTaskCategoryFilter>")>
        <cfset ArrayAppend(p, "      <MapCustomProperties>false</MapCustomProperties>")>
        <cfset ArrayAppend(p, "      <UserDefinedCustomPropertyMappings />")>
        <cfset ArrayAppend(p, "    </MappingConfiguration>")>
    <cfelse>
        <cfset ArrayAppend(p, '    <MappingConfiguration xsi:type="ContactMappingConfiguration">')>
        <cfset ArrayAppend(p, "      <MapAnniversary>true</MapAnniversary>")>
        <cfset ArrayAppend(p, "      <MapBirthday>true</MapBirthday>")>
        <cfset ArrayAppend(p, "      <MapContactPhoto>true</MapContactPhoto>")>
        <cfset ArrayAppend(p, "      <KeepOutlookPhoto>false</KeepOutlookPhoto>")>
        <cfset ArrayAppend(p, "      <KeepOutlookFileAs>true</KeepOutlookFileAs>")>
        <cfset ArrayAppend(p, "      <FixPhoneNumberFormat>false</FixPhoneNumberFormat>")>
        <cfset ArrayAppend(p, "      <MapOutlookEmail1ToWork>false</MapOutlookEmail1ToWork>")>
        <cfset ArrayAppend(p, "      <WriteImAsImpp>false</WriteImAsImpp>")>
        <cfset ArrayAppend(p, "      <DefaultImServicType>AIM</DefaultImServicType>")>
        <cfset ArrayAppend(p, "      <MapDistributionLists>false</MapDistributionLists>")>
        <cfset ArrayAppend(p, "      <DistributionListType>Sogo</DistributionListType>")>
        <cfset ArrayAppend(p, "    </MappingConfiguration>")>
    </cfif>
    <cfset ArrayAppend(p, "    <ProfileTypeOrNull>Nextcloud</ProfileTypeOrNull>")>
    <cfset ArrayAppend(p, "  </Options>")>
    <cfset cdspXml &= ArrayToList(p, cdspNl) & cdspNl>
</cfloop>
<cfset cdspXml &= "</ArrayOfOptions>" & cdspNl>
