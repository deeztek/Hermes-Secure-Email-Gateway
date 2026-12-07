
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

<!---
Inputs: recipient, password1, form.recipient_id, form.validity,
form.encryption, form.algorithm, getcadetails, url.type.
The callers validate these for the user; they are checked again here
because every one of them is written into a generated shell script.
The password is single-quoted for the shell (Replace, not REReplace, so a
backslash or dollar sign in it is never read as a back-reference).
--->
<cfif NOT IsValid("integer", form.recipient_id)
    OR NOT ListFind("365,730,1095,1460,1825", form.validity)
    OR NOT ListFind("2048,4096", form.encryption)
    OR NOT ListFind("sha1,sha256,sha512", form.algorithm)
    OR REFind("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z0-9-]{2,}$", recipient) EQ 0
    OR REFind("^[A-Za-z0-9._-]+$", getcadetails.ca_directory) EQ 0
    OR REFind("[\x00-\x1F\x7F]", password1) GT 0>
  <cfset m="Create Recipient Certificate: invalid certificate parameters">
  <cfinclude template="error.cfm">
  <cfabort>
</cfif>
<cfset certPasswordQuoted = "'" & Replace(password1, "'", "'\''", "ALL") & "'">

<cfinclude template="generate_customtrans.cfm">

<!--- GET ANY EXISTING CERTIFICATES FROM DJIGZO --->
<cfquery name="getdjigzocertificates" datasource="djigzo">
select * from cm_certificates_email where cm_email=<cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
</cfquery>

<!--- IF CERTIFICATES EXIST DUMP THEM INTO THE TEMP_TABLE FOR LATER COMPARISON --->
<cfif #getdjigzocertificates.recordcount# GTE 1>

  <cfloop query="getdjigzocertificates">
  
  <cfoutput>
  <cfquery name="insertcerts" datasource="hermes">
  insert into temp_table 
  (session_id, djigzo_certificate_id, recipient_id)
  values
  (<cfqueryparam value="#customtrans3#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#cm_certificates_id#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#form.recipient_id#" cfsqltype="cf_sql_integer">)
  </cfquery>
  </cfoutput>
  
  </cfloop>

  <!--- /CFIF #getdjigzocertificates.recordcount# GTE 1 --->
  </cfif>

  <!--- SET CERTIFICATE EXPIRATION DATE --->
  <cfset datenow=#DateFormat(Now(),"yyyy-mm-dd")#>
  <cfset certexpires = DateAdd('d', #form.validity#, #datenow#)>
  <cfset certexpires =#DateFormat(certexpires,"yyyy-mm-dd")#>
  

  <cffile action="read" file="/opt/hermes/CA/#getcadetails.ca_directory#/root_ca/serial" variable="currentserial2">
  <cfset currentserial = rereplace(currentserial2, "[[:space:]]", "", "all")>
  
  <cfset rcpt_name = rereplace(recipient, "[^A-Za-z0-9]+", "", "all")>


<cffile action="read" file="/opt/hermes/scripts/create_smime_certficate.sh" variable="temp">


<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "CA-DIRECTORY", getcadetails.ca_directory, "ALL")#" addnewline="no">

<cffile action="read" file="/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh" variable="temp">

<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "THE-RECIPIENT", recipient, "ALL")#" addnewline="no">
    
<cffile action="read" file="/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh" variable="temp">

<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "THE-ENCRYPTION", form.encryption, "ALL")#" addnewline="no">
    
<cffile action="read" file="/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh" variable="temp">

<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "THE-ALGORITHM", form.algorithm, "ALL")#" addnewline="no">
    
<cffile action="read" file="/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh" variable="temp">

<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "THE-VALIDITY", form.validity, "ALL")#" addnewline="no">
    
<cffile action="read" file="/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh" variable="temp">

<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "THE-PASSWORD", certPasswordQuoted, "ALL")#" addnewline="no">
    
<cffile action="read" file="/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh" variable="temp">

<cffile action = "write"
    file = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
    output = "#Replace(temp, "RCPT-NAME", rcpt_name & "_" & customtrans3, "ALL")#" addnewline="no">

<cfexecute name = "/bin/chmod"
arguments="+x /opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
timeout = "60">
</cfexecute>

<cfexecute name = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh"
timeout = "240"
outputfile ="/dev/null"
arguments="-inputformat none">
</cfexecute>


<cfset filelocation  = "/opt/hermes/tmp/#customtrans3#_create_smime_certficate.sh">

<cfif fileExists(filelocation)>
<cffile action = "delete" file = "#filelocation#">
      
<!--- /CFIF fileExists(filelocation) --->
</cfif>
    
<cfset filelocation  = "/opt/hermes/CA/#getcadetails.ca_directory#/root_ca/newcerts/#currentserial#.pem">
    
<cfif fileExists(filelocation)>
<cffile action = "delete" file = "#filelocation#">

<!--- /CFIF fileExists(filelocation) --->
</cfif>

<!--- GET RECIPIENT CERTIFICATES FROM DJIGZO WHICH SHOULD INCLUDE THE NEW CERTIFICATE THAT WAS JUST ADDED --->
<cfquery name="getdjigzocertificates2" datasource="djigzo">
  select * from cm_certificates_email where cm_email=<cfqueryparam value="#recipient#" cfsqltype="cf_sql_varchar">
  </cfquery>

<!--- IF NO CERTIFICATES EXIST THAT MEANS THERE WAS A PROBLEM ADDING THE CERTIFICATE TO DJIGZO SO THROW ERROR --->
<cfif #getdjigzocertificates2.recordcount# LT 1>


<cfset m="Create Recipient Certificate: getdjigzocertificates2.recordcount LT 1">
<cfinclude template="error.cfm">
<cfabort>

<cfelseif #getdjigzocertificates2.recordcount# GTE 1>

<!--- COMPARE AGAINST RECIPIENT CERTIFICATES THAT WERE INSERTED INTO THE TEMP TABLE PREVIOUSLY --->
  <cfloop query="getdjigzocertificates2">
  
  <cfquery name="exists" datasource="hermes">
  select djigzo_certificate_id, recipient_id, session_id from temp_table where session_id=<cfqueryparam value="#customtrans3#" cfsqltype="cf_sql_varchar">
  and recipient_id=<cfqueryparam value="#form.recipient_id#" cfsqltype="cf_sql_integer"> and djigzo_certificate_id=<cfqueryparam value="#cm_certificates_id#" cfsqltype="cf_sql_varchar">
  </cfquery>
  
  <!--- IF DOES NOT EXIST THEN THIS IS THE NEW CERTIFICATE SO GET THUMBPRINT AND CERTIFICATE ID IN ORDER TO INSERT INTO DJIGZO CERTIFICATE TRUST LIST TABLES (CM_CTL, CM_CTL_CM_NAME_VALUES) AND HERMES RECIPIENT_CERTIFICATES OR EXTERNAL_RECIPIENT_CERTIFICATES TABLES LATER  --->
  <cfif #exists.recordcount# LT 1>

  <cfquery name="getcertprint" datasource="djigzo">
  select cm_id, cm_thumbprint from cm_certificates where cm_id='#cm_certificates_id#'
  </cfquery>

  <cfset thumbprint="#getcertprint.cm_thumbprint#">
  <cfset djigzo_certificate_id="#getcertprint.cm_id#">

  <!--- /CFIF exists.recordcount LT 1 --->
  </cfif>

  </cfloop>


<!--- DELETE RECIPIENT CERTIFICATES THAT WERE INSERTED INTO THE TEMP TABLE PREVIOUSLY --->
  <cfquery name="deletetemp" datasource="hermes">
    delete from temp_table where session_id='#customtrans3#'
    </cfquery>
  
  <!--- GET THE MAXIMUM CM_ID FROM CM_CTL --->
  <cfquery name="getmax" datasource="djigzo">
  SELECT max(cm_id) as maxid FROM cm_ctl
  </cfquery>

  <!--- GENERATE NEXT CM_ID BY ADDING 1 TO THE PREVIOUS ID OR IF BLANK MAKE IT ZERO --->
  <cfif #getmax.maxid# is "">
  <cfset maxid2=0>
  <cfset nextid=#maxid2#+1>
  <cfelseif #getmax.maxid# is not "">
  <cfset nextid=#getmax.maxid#+1>

  <!--- /CFIF #getmax.maxid# is --->
  </cfif>
  
  <!--- INSERT INTO CM_CTL TABLE --->
  <cfquery name="insertctl" datasource="djigzo">
  insert into cm_ctl (cm_id, cm_name, cm_thumbprint) values ('#nextid#', 'global', '#thumbprint#')
  </cfquery>
  
  <!--- INSERT INTO CM_CTL_CM_NAME_VALUES TABLE --->
  <cfquery name="insertctlnamewhitelisted" datasource="djigzo">
  insert into cm_ctl_cm_name_values (cm_ctl, cm_value, cm_name) values ('#nextid#', 'whitelisted', 'status')
  </cfquery>
  
<!--- INSERT INTO CM_CTL_CM_NAME_VALUES TABLE --->
  <cfquery name="insertctlnameexpired" datasource="djigzo">
  insert into cm_ctl_cm_name_values (cm_ctl, cm_value, cm_name) values ('#nextid#', 'false', 'allowExpired')
  </cfquery>

<!--- GET HERMES.KEY --->
<cffile action="read" file="/opt/hermes/keys/hermes.key" variable="theKey">

<!-- ENCRYPT PASSWORD -->
<cfset encryptedPassword=encrypt(password1, #theKey#, "AES", "Base64")>

<!--- IF URL.TYPE IS 1 THEN RELAY RECIPIENT --->
<cfif #url.type# is "1">

  <cfquery name="insert" datasource="hermes">
    insert into recipient_certificates
    (user_id, ca_id, validity, encryption, algorithm, smime_certificate_key, smime_certificate_request, smime_certificate_name, pfx_certificate_name, smime_certificate_password, smime_certificate_expiration, serial, thumbprint, djigzo_certificate_id)
    values
    (<cfqueryparam value="#form.recipient_id#" cfsqltype="cf_sql_integer">, <cfqueryparam value="#ca#" cfsqltype="cf_sql_integer">, <cfqueryparam value="#validity#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#encryption#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#algorithm#" cfsqltype="cf_sql_varchar">, '#rcpt_name#_#customtrans3#_key.pem', '#rcpt_name#_#customtrans3#.csr', '#rcpt_name#_#customtrans3#_cert.pem', '#rcpt_name#_#customtrans3#.pfx', '#encryptedPassword#', '#certexpires#', '#currentserial#', '#thumbprint#', '#djigzo_certificate_id#')
    </cfquery>

<!--- IF URL.TYPE IS 2 THEN EXTERNAL RECIPIENT --->
<cfelseif #url.type# is "2">

  <cfquery name="insert" datasource="hermes">
    insert into recipient_certificates
    (user_id, ca_id, validity, encryption, algorithm, smime_certificate_key, smime_certificate_request, smime_certificate_name, pfx_certificate_name, smime_certificate_password, smime_certificate_expiration, serial, thumbprint, djigzo_certificate_id, external)
    values
    (<cfqueryparam value="#form.recipient_id#" cfsqltype="cf_sql_integer">, <cfqueryparam value="#ca#" cfsqltype="cf_sql_integer">, <cfqueryparam value="#validity#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#encryption#" cfsqltype="cf_sql_varchar">, <cfqueryparam value="#algorithm#" cfsqltype="cf_sql_varchar">, '#rcpt_name#_#customtrans3#_key.pem', '#rcpt_name#_#customtrans3#.csr', '#rcpt_name#_#customtrans3#_cert.pem', '#rcpt_name#_#customtrans3#.pfx', '#encryptedPassword#', '#certexpires#', '#currentserial#', '#thumbprint#', '#djigzo_certificate_id#', '1')
    </cfquery>
    
    <!--- /CFIF URL.TYPE IS "1" OR "2" --->
    </cfif>


<!--- /CFIF #getdjigzocertificates2.recordcount#  --->
</cfif> 
