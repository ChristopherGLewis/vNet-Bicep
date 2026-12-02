// ------------------------------------------------------------
// Snapshot test - two vNets in different regions.
//
//  vnet00 sets vNetLocation to eastus2, so the vNet and the route
//  tables/NSGs for its subnets must all land in eastus2.
//  vnet01 has no vNetLocation, so it falls back to the resource group
//  location (Test-Snapshots.ps1 uses centralus).
//
// Regenerate the snapshot after an intended change with
//   .\tests\Test-Snapshots.ps1 -Update
// ------------------------------------------------------------
using '../vNet2.bicep'

param vNetArray = [
  {
    vNetName: 'vnet00'
    vNetLocation: 'eastus2'
    NetworkType: 'Hub'
    vNetAddressSpace: '10.200.0.0/24'
    subnets: [
      {
        vNetName: 'vnet00'
        subnetName: 'GatewaySubnet'
        SubnetAddressSpace: '10.200.0.0/27'
        serviceEndpoints: []
        securityRules: []
        routes: []
      }
      {
        vNetName: 'vnet00'
        subnetName: 'AzureBastionSubnet'
        SubnetAddressSpace: '10.200.0.32/27'
        serviceEndpoints: []
        securityRules: []
        routes: []
      }
      {
        vNetName: 'vnet00'
        subnetName: 'Management'
        SubnetAddressSpace: '10.200.0.128/25'
        serviceEndpoints: []
        securityRules: []
        routes: []
      }
    ]
  }
  {
    vNetName: 'vnet01'
    NetworkType: 'Spoke'
    vNetAddressSpace: '10.200.1.0/24'
    subnets: [
      {
        vNetName: 'vnet01'
        subnetName: 'webtier'
        SubnetAddressSpace: '10.200.1.0/26'
        serviceEndpoints: []
        securityRules: []
        routes: []
      }
    ]
  }
]

// Same flattening Deploy-Network.ps1 does with $vnetArray.subnets
param subnetArray = flatten(map(vNetArray, v => v.subnets))
