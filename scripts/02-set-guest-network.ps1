<#
  02-set-guest-network.ps1
  What: Sets a static IP, gateway, lab DNS and Central time inside a guest over PowerShell Direct.
  When: Right after Windows setup, before rename or domain join.
  Example: .\02-set-guest-network.ps1 -VMName VAULT01 -IPAddress 192.168.50.20
#>
param(
  [Parameter(Mandatory)] [string]$VMName,
  [Parameter(Mandatory)] [string]$IPAddress,
  [string]$Gateway = "192.168.50.1",
  [string]$Dns = "192.168.50.10"
)
$cred = Get-Credential -UserName "Administrator" -Message "$VMName local admin"
Invoke-Command -VMName $VMName -Credential $cred -ScriptBlock {
  param($ip, $gw, $dns)
  $nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
  New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $ip -PrefixLength 24 -DefaultGateway $gw
  Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $dns
  Set-TimeZone -Id "Central Standard Time"
} -ArgumentList $IPAddress, $Gateway, $Dns
