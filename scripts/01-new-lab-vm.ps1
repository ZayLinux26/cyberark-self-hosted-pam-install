<#
  01-new-lab-vm.ps1
  What: Creates a Gen 2 lab VM on the LabNAT switch with static memory and no automatic checkpoints.
  When: Run on CALAB-HOST01 once per server, before installing Windows.
  Example: .\01-new-lab-vm.ps1 -Name VAULT01 -MemoryGB 8 -DiskGB 80
#>
param(
  [Parameter(Mandatory)] [string]$Name,
  [int]$MemoryGB = 8,
  [int]$DiskGB = 80,
  [int]$CpuCount = 2,
  [string]$IsoPath = "V:\ISO\SERVER_EVAL_x64FRE_en-us.iso"
)
New-VM -Name $Name -Generation 2 -MemoryStartupBytes ($MemoryGB * 1GB) `
  -NewVHDPath "V:\Hyper-V\VHDs\$Name.vhdx" -NewVHDSizeBytes ($DiskGB * 1GB) `
  -SwitchName LabNAT -Path "V:\Hyper-V\VMs"
Set-VMProcessor $Name -Count $CpuCount
Set-VMMemory $Name -DynamicMemoryEnabled $false
Set-VM $Name -AutomaticCheckpointsEnabled $false
Add-VMDvdDrive -VMName $Name -Path $IsoPath
Set-VMFirmware $Name -FirstBootDevice (Get-VMDvdDrive $Name)
Write-Host "After Windows is installed, run:"
Write-Host "  Set-VMFirmware $Name -FirstBootDevice (Get-VMHardDiskDrive $Name)"
