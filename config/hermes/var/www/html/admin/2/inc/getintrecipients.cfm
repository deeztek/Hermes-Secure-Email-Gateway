
<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2021. All Rights Reserved.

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

<cfparam name="form.request" default="">
<cfparam name="form.search" default="">
<cfparam name="form.id" default="">
<cfif #form.request# is "1">

    <!--- Search text: address characters only, at most 254 --->
    <cfif Len(form.search) GT 254 OR REFind("[^A-Za-z0-9@._+\-]", form.search) GT 0>
        <cfoutput>[]</cfoutput>
        <cfabort>
    </cfif>
       

    <!--- LIMIT added because the caller now fetches on FOCUS as well as on
         keystroke, so an empty search reaches here and `LIKE '%%'` would
         return every relay recipient on the system. 50 is a picker's worth:
         enough to browse when the field is first clicked, and typing narrows
         it. Sorted so the capped slice is stable rather than whatever order
         the storage engine returns. --->
    <cfquery name = "getrecipients" datasource="hermes">
        select id, recipient from recipients where recipient like <cfqueryparam cfsqltype="cf_sql_varchar" value="%#form.search#%"> and domain is NULL and (recipient_type = 'relay' or recipient_type is null)
        order by recipient asc
        limit 50
        </cfquery>

        
    <cfif #getrecipients.recordcount# GTE 1>
        


        <cfset dataArray = [] />
        <cfloop query="getrecipients">
            
                <cfscript> 
                dataStruct = {};
                dataStruct["value"] = getrecipients.id;
                dataStruct["label"] = getrecipients.recipient;
                dataArray.append(dataStruct);
                </cfscript> 
         
        </cfloop>
       
       
       
        <cfset response = serializejson(dataArray)>
       
        <cfoutput>#response#</cfoutput>
    
<cfelse>

</cfif>

<cfelseif #form.request# is "2">
    <cfif NOT IsValid("integer", form.id)>
        <cfoutput>[]</cfoutput>
        <cfabort>
    </cfif>
    <cfquery name = "getcertificates" datasource="hermes">
        select * from system_certificates where id = <cfqueryparam value="#form.id#" cfsqltype="cf_sql_integer">
        </cfquery>

<cfif #getcertificates.recordcount# GTE 1>

    <cfset dataArray = [] />
    <cfloop query="getcertificates">

        <cfscript> 
            dataStruct = {};
            dataStruct["id"] = getcertificates.id;
            dataStruct["type"] = getcertificates.type;
            dataStruct["subject"] = getcertificates.subject;
            dataStruct["issuer"] = getcertificates.issuer;
            dataStruct["serial"] = getcertificates.serial;
            dataStruct["fingerprint"] = getcertificates.fingerprint;
            dataStruct["friendlyname"] = getcertificates.friendly_name;
            dataArray.append(dataStruct);
            </cfscript> 
       
    </cfloop>

   <cfset certificates_arr = serializejson(dataArray)>
   
    <cfoutput>#certificates_arr#</cfoutput>
<cfelse>

</cfif>

</cfif>