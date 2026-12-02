#Requires -Version 7.0
<#
.SYNOPSIS
  Offline tests for the vNet templates using 'bicep snapshot'.

.DESCRIPTION
  For every tests\*.bicepparam file this:
    1. Runs 'bicep snapshot --mode Validate' so any change to what the
       template would deploy fails until the snapshot is regenerated.
    2. Checks the predicted resources:
         - each vNet is in its vNetLocation, or the resource group
           location when vNetLocation isn't set,
         - every route table/NSG id attached to a subnet points at a
           route table/NSG the template actually deploys, and
         - that route table/NSG is in the same region as the subnet's vNet.

  No Azure login is needed.  Requires the Bicep CLI (0.36 or later) on PATH,
  or pass its path with -Bicep.

.EXAMPLE
  .\tests\Test-Snapshots.ps1

.EXAMPLE
  .\tests\Test-Snapshots.ps1 -Update   #Regenerate the snapshots after an intended change
#>
[CmdletBinding()]
Param(
  [Parameter(Mandatory = $false)]
  [switch] $Update,

  [Parameter(Mandatory = $false)]
  [string] $Bicep = 'bicep'
)

#Fixed deployment scope so the snapshots are stable
$SubscriptionId = '00000000-0000-0000-0000-000000000000'
$ResourceGroup = 'rgNetworking'
$Location = 'centralus'

$Mode = if ($Update) { 'Overwrite' } else { 'Validate' }
$Failures = [System.Collections.Generic.List[string]]::new()

Function Test-SubnetReferences {
  param (
    [string] $Name,
    [string] $VNetLocation,
    $Subnet,
    [hashtable] $Resources
  )
  foreach ($prop in 'networkSecurityGroup', 'routeTable') {
    $ref = $Subnet.properties.$prop
    if ($null -eq $ref) { continue }
    $target = $Resources[$ref.id.ToLowerInvariant()]
    if ($null -eq $target) {
      $Failures.Add("$($Name): $prop '$($ref.id)' is not deployed by the template")
    } elseif ($target.location -ne $VNetLocation) {
      $Failures.Add("$($Name): $prop '$($target.name)' is in '$($target.location)' but the vNet is in '$VNetLocation'")
    }
  }
}

$ParamFiles = Get-ChildItem -Path $PSScriptRoot -Filter '*.bicepparam'
foreach ($ParamFile in $ParamFiles) {
  Write-Host "  $($ParamFile.Name)" -ForegroundColor Green
  & $Bicep snapshot $ParamFile.FullName --mode $Mode `
    --subscription-id $SubscriptionId --resource-group $ResourceGroup --location $Location
  if ($LASTEXITCODE -ne 0) {
    $Failures.Add("$($ParamFile.Name): bicep snapshot --mode $Mode failed")
    continue
  }

  $SnapshotFile = [IO.Path]::ChangeExtension($ParamFile.FullName, '.snapshot.json')
  $Predicted = (Get-Content -Raw $SnapshotFile | ConvertFrom-Json).predictedResources
  $Resources = @{}
  foreach ($r in $Predicted) { $Resources[$r.id.ToLowerInvariant()] = $r }

  #Each vNet lands in its vNetLocation (or the resource group location)
  $ParamJson = (& $Bicep build-params $ParamFile.FullName --stdout | ConvertFrom-Json).parametersJson
  $VNetArray = ($ParamJson | ConvertFrom-Json).parameters.vNetArray.value
  foreach ($v in $VNetArray) {
    $expected = if ($v.vNetLocation) { $v.vNetLocation } else { $Location }
    $vnet = $Predicted | Where-Object { $_.type -eq 'Microsoft.Network/virtualNetworks' -and $_.name -eq $v.vNetName }
    if ($null -eq $vnet) {
      $Failures.Add("$($ParamFile.Name) $($v.vNetName): vNet is not deployed by the template")
    } elseif ($vnet.location -ne $expected) {
      $Failures.Add("$($ParamFile.Name) $($v.vNetName): vNet is in '$($vnet.location)', expected '$expected'")
    }
  }

  #Subnets defined inline on the vNet
  foreach ($vnet in $Predicted | Where-Object type -eq 'Microsoft.Network/virtualNetworks') {
    foreach ($subnet in $vnet.properties.subnets) {
      Test-SubnetReferences -Name "$($ParamFile.Name) $($vnet.name)/$($subnet.name)" `
        -VNetLocation $vnet.location -Subnet $subnet -Resources $Resources
    }
  }
  #Subnets deployed as separate child resources (subnet-*.bicep modules)
  foreach ($subnet in $Predicted | Where-Object type -eq 'Microsoft.Network/virtualNetworks/subnets') {
    $vnetId = ($subnet.id -split '/subnets/')[0]
    $vnet = $Resources[$vnetId.ToLowerInvariant()]
    Test-SubnetReferences -Name "$($ParamFile.Name) $($subnet.name)" `
      -VNetLocation $vnet.location -Subnet $subnet -Resources $Resources
  }
}

if ($Failures.Count -gt 0) {
  $Failures | ForEach-Object { Write-Host "FAIL: $_" -ForegroundColor Red }
  exit 1
}
Write-Host "All $($ParamFiles.Count) snapshot tests passed." -ForegroundColor Green
