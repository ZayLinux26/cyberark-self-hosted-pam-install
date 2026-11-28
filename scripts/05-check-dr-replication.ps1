<#
  05-check-dr-replication.ps1
  What: Shows the DR service state and the last replication lines from padr.log on DRVAULT01.
  When: Any time you want proof the DR Vault is in sync. Look for "Replicate cycle ended".
#>
$cred = Get-Credential -UserName "Administrator" -Message "DRVAULT01 local admin"
Invoke-Command -VMName DRVAULT01 -Credential $cred -ScriptBlock {
  Get-Service | Where-Object DisplayName -like "*Disaster*" | Select-Object DisplayName, Status
  Get-Content "C:\Program Files (x86)\PrivateArk\PADR\Logs\padr.log" -Tail 15
}
