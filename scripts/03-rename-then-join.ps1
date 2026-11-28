<#
  03-rename-then-join.ps1
  What: Renames a guest, waits for the reboot, then joins meridian.lab. Two steps on purpose:
        doing both in one Add-Computer call failed with "The directory service is busy."
  When: Domain-joined servers only (PVWA01, CPM01, PSM01). The Vaults stay in a workgroup.
  Example: .\03-rename-then-join.ps1 -VMName PVWA01
#>
param([Parameter(Mandatory)] [string]$VMName)
$local = Get-Credential -UserName "Administrator" -Message "$VMName local admin"
$dcred = Get-Credential -UserName "MERIDIANLAB\Administrator" -Message "Domain admin"

Invoke-Command -VMName $VMName -Credential $local -ScriptBlock {
  param($n) Rename-Computer -NewName $n -Force -Restart
} -ArgumentList $VMName
Write-Host "Waiting for $VMName to reboot..."
Start-Sleep -Seconds 90

Invoke-Command -VMName $VMName -Credential $local -ScriptBlock {
  param($c) Add-Computer -DomainName meridian.lab -Credential $c -Restart -Force
} -ArgumentList $dcred
Write-Host "Joined. Check for a DNS A record on DC01; add one if it is missing."
