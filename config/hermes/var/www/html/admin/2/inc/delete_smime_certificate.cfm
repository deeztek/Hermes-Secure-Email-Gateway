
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

<!-- DELETE CERTIFICATE AND KEYSTORE FROM DJIGZO STARTS HERE -->


<cfquery name="getthumbprint" datasource="djigzo">
    select cm_id, cm_thumbprint, cm_key_alias from cm_certificates where cm_id=<cfqueryparam value="#getcerts.djigzo_certificate_id#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfquery name="delete1" datasource="djigzo">
    delete from cm_certificates_email where cm_certificates_id=<cfqueryparam value="#getcerts.djigzo_certificate_id#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfquery name="delete2" datasource="djigzo">
    delete from cm_certificates where cm_id=<cfqueryparam value="#getcerts.djigzo_certificate_id#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfquery name="getctl" datasource="djigzo">
    select * from cm_ctl where cm_thumbprint=<cfqueryparam value="#getthumbprint.cm_thumbprint#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfif #getctl.recordcount# GTE 1>
  
    <cfquery name="delete4" datasource="djigzo">
    delete from cm_ctl_cm_name_values where cm_ctl=<cfqueryparam value="#getctl.cm_id#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfquery name="delete3" datasource="djigzo">
    delete from cm_ctl where cm_thumbprint=<cfqueryparam value="#getthumbprint.cm_thumbprint#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <!-- /CFIF for getctl.recordcount -->
    </cfif>
    
    <cfquery name="getkeystore" datasource="djigzo">
    select * from cm_keystore where cm_alias=<cfqueryparam value="#getthumbprint.cm_key_alias#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfif #getkeystore.recordcount# GTE 1>
  
    <cfquery name="delete5" datasource="djigzo">
    delete from cm_keystore where cm_alias=<cfqueryparam value="#getthumbprint.cm_key_alias#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <!-- /CFIF for getkeystore.recordcount -->
    </cfif>
    
    
    <!-- DELETE CERTIFICATE AND KEYSTORE FROM DJIGZO ENDS HERE -->
    
    <!-- DELETE FROM HERMES CERTITIFCATE STORE STARTS HERE -->
    
    <cfif #getcerts.external_ca# is not "1">
  
    <cfoutput>
    <cfquery name="getca" datasource="hermes">
    select ca_directory from ca_settings where id=<cfqueryparam value="#getcerts.ca_id#" cfsqltype="cf_sql_varchar">
    </cfquery>
    
    <cfset smime_certificate_name2="/opt/hermes/CA/#getca.ca_directory#/root_ca/newcerts/#getcerts.smime_certificate_name#">
  
    <cfif fileExists(smime_certificate_name2)> 
  
    <cffile 
    action = "delete"
    file = "#smime_certificate_name2#">
  
     <!--- /CFIF fileExists() --->
    </cfif>
    
    <cfset smime_certificate_request2="/opt/hermes/CA/#getca.ca_directory#/root_ca/requests/#getcerts.smime_certificate_request#">  
  
    <cfif fileExists(smime_certificate_request2)>    
    <cffile
        action = "delete"
        file = "#smime_certificate_request2#">
  
    <!--- /CFIF fileExists() --->
    </cfif>
        
    <cfset smime_certificate_key2="/opt/hermes/CA/#getca.ca_directory#/root_ca/private/#getcerts.smime_certificate_key#"> 
  
    <cfif fileExists(smime_certificate_key2)>  
    <cffile
        action = "delete"
        file = "#smime_certificate_key2#">
  
    <!--- /CFIF fileExists() --->
    </cfif>
        
    <cfset pfx_certificate_name2="/opt/hermes/CA/#getca.ca_directory#/root_ca/PFX/#getcerts.pfx_certificate_name#">    
  
    <cfif fileExists(pfx_certificate_name2)>     
    <cffile
        action = "delete"
        file = "#pfx_certificate_name2#">
  
    <!--- /CFIF fileExists() --->
    </cfif>  
  
    </cfoutput>
    
    <cfelseif #getcerts.external_ca# is "1">
  
    <cfoutput>
  
    <cfset pfx_certificate_name2="/opt/hermes/HermesExternalCACerts/#getcerts.pfx_certificate_name#"> 
  
    <cfif fileExists(pfx_certificate_name2)>     
    <cffile
        action = "delete"
        file = "#pfx_certificate_name2#">
  
    <!--- /CFIF fileExists() --->
    </cfif> 
    
    </cfoutput>
    
    <!-- /CFIF for getcerts.external_ca -->
    </cfif>
    
    <cfquery name="deletecert" datasource="hermes">
    delete from recipient_certificates where id=<cfqueryparam value="#form.certificate_id#" cfsqltype="cf_sql_varchar">
    </cfquery>

    <!--- Disable S/MIME encryption if no certificates remain for this recipient --->
    <cfquery name="remainingCerts" datasource="hermes">
        SELECT id FROM recipient_certificates
        WHERE user_id = <cfqueryparam value="#getcerts.user_id#" cfsqltype="cf_sql_integer">
        LIMIT 1
    </cfquery>
    <cfif remainingCerts.recordcount LT 1>
        <cfquery datasource="hermes">
            UPDATE recipients SET smime_enabled = '2'
            WHERE id = <cfqueryparam value="#getcerts.user_id#" cfsqltype="cf_sql_integer">
        </cfquery>
        <!--- Disable S/MIME in Ciphermail --->
        <cfquery name="getRecipientEmail" datasource="hermes">
            SELECT recipient FROM recipients WHERE id = <cfqueryparam value="#getcerts.user_id#" cfsqltype="cf_sql_integer">
        </cfquery>
        <cfif getRecipientEmail.recordcount GTE 1>
            <cftry>
                <cfexecute name="/usr/local/bin/docker"
                    arguments="exec hermes_ciphermail /usr/bin/java -cp /usr/share/djigzo/lib/* mitm.application.djigzo.tools.CLITool --set-property user.sMIMEEnabled --value false --email #getRecipientEmail.recipient#"
                    timeout="60" variable="smimeDisableResult" errorVariable="smimeDisableError">
                </cfexecute>
            <cfcatch type="any"></cfcatch>
            </cftry>
        </cfif>
    </cfif>

    <!-- DELETE FROM HERMES CERTITIFCATE STORE ENDS HERE --> 