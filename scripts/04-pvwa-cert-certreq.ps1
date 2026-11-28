<#
  04-pvwa-cert-certreq.ps1
  What: Issues a WebServer cert for PVWA from Meridian-Lab-Root-CA without the PowerShell Direct
        double hop, then binds it to 443. Get-Certificate over PS Direct failed with
        CERTSRV_E_TEMPLATE_DENIED, so the request file is moved instead of the credentials.
  When: AFTER PVWA setup.exe. The installer replaces the 443 binding with a self-signed cert.
#>
param(
  [string]$Fqdn = "pvwa01.meridian.lab",
  [string]$Share = "V:\Transfer"
)
$dcred = Get-Credential -UserName "MERIDIANLAB\Administrator"
New-Item -ItemType Directory -Path $Share -Force | Out-Null

# 1. Create the request on PVWA01
$req = Invoke-Command -VMName PVWA01 -Credential $dcred -ScriptBlock {
  param($fqdn)
  $inf = @"
[NewRequest]
Subject = "CN=$fqdn"
KeyLength = 2048
Exportable = FALSE
MachineKeySet = TRUE
KeySpec = 1
[Extensions]
2.5.29.17 = "{text}"
_continue_ = "dns=$fqdn&"
"@
  Set-Content C:\pvwa.inf $inf
  certreq -new -q C:\pvwa.inf C:\pvwa.req | Out-Null
  Get-Content C:\pvwa.req -Raw
} -ArgumentList $Fqdn
Set-Content "$Share\pvwa.req" $req

# 2. Submit on DC01
$cer = Invoke-Command -VMName DC01 -Credential $dcred -ScriptBlock {
  param($r)
  Set-Content C:\pvwa.req $r
  certreq -submit -q -attrib "CertificateTemplate:WebServer" `
    -config "DC01.meridian.lab\Meridian-Lab-Root-CA" C:\pvwa.req C:\pvwa.cer | Out-Null
  Get-Content C:\pvwa.cer -Raw
} -ArgumentList $req

# 3. Accept and bind on PVWA01. Filter on Issuer, not Subject: the installer's
#    self-signed cert has the same Subject.
Invoke-Command -VMName PVWA01 -Credential $dcred -ScriptBlock {
  param($c)
  Set-Content C:\pvwa.cer $c
  certreq -accept -q C:\pvwa.cer | Out-Null
  $th = (Get-ChildItem Cert:\LocalMachine\My |
         Where-Object Issuer -like "*Meridian*" |
         Sort-Object NotAfter -Descending | Select-Object -First 1).Thumbprint
  if (-not $th) { throw "No Meridian-issued cert found" }
  netsh http delete sslcert ipport=0.0.0.0:443 | Out-Null
  netsh http add sslcert ipport=0.0.0.0:443 certhash=$th `
    appid="{4dc3e181-e14b-4a21-b022-59fc669b0914}" certstorename=MY
  iisreset
} -ArgumentList $cer
