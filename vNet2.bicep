// ------------------------------------------------------------
// VNet - Build a vnet w/ subnets
//
// Use this table for sub-object creation
//                        NSG    RouteTable  ServEndPt
//  GatewaySubnet                    X
//  AzureBastionSubnet     ?
//  AzureFirewallSubnet              X
//  <AllOthers>            X         X           X
// ------------------------------------------------------------

//Special vNet/Subnet objects
param vNetArray array
param subnetArray array

//Region for each vNet, keyed by vNet name.  vNetLocation is optional and
//falls back to the resource group location.  Route tables and NSGs have to
//be in the same region as the vNet whose subnets they're attached to, so
//they're looked up here by the subnet's vNetName.
var vNetLocations = toObject(vNetArray, v => v.vNetName, v => v.?vNetLocation ?? resourceGroup().location)

param tags object = {
  'Environment': 'prop'
  'Location': 'usce'
  'application': 'Network'
  'ALL_CAPS': 'ALL_CAPS'
  'all_lower': 'all_lower'
  'Mixed_Case' : 'Mixed_Case'
}

//Special Subnets
var subnetRTOnly = [
  'GatewaySubnet'
  'AzureFirewallSubnet'
]
var subnetNone = [
  'AzureBastionSubnet' //Bastion can have an NSG.  This code doesn't support it
]
var subnetNSGOnly = [
  //  'AzureBastionSubnet'
]

//This is an array of all the above so we can separate special subnets
//from "normal" subnets
var specialSubnet = [
  'GatewaySubnet'
  'AzureBastionSubnet'
  'AzureFirewallSubnet'
]

//Create route tables for subnets that require them
@batchSize(1)
module RouteTable 'modules/routetable.bicep' = [for (subnet, i) in subnetArray: if (contains(subnetRTOnly, subnet.subnetName) || !contains(specialSubnet, subnet.subnetName)) {
  name: 'RouteTable-${subnet.vNetName}-${subnet.subnetName}-rt-${i}'
  scope: resourceGroup()
  params: {
    rtName: '${subnet.vNetName}-${subnet.subnetName}-rt'
    location: vNetLocations[subnet.vNetName]
    disableBGPProp: true
    routes: subnet.routes
    tags: tags
  }
}]
//Create NSG tables for subnets that require them
module NSGTable 'modules/networksecuritygroup.bicep' = [for (subnet, i) in subnetArray: if (contains(subnetNSGOnly, subnet.subnetName) || !contains(specialSubnet, subnet.subnetName)) {
  name: 'NSGTable-${subnet.vNetName}-${subnet.subnetName}-nsg-${i}'
  scope: resourceGroup()
  params: {
    nsgName: '${subnet.vNetName}-${subnet.subnetName}-nsg'
    location: vNetLocations[subnet.vNetName]
    secRules: subnet.securityRules
    tags: tags
  }
}]

//Vnet build out
@batchSize(1)
resource vnet 'Microsoft.Network/virtualNetworks@2020-06-01' = [for (vnet, i) in vNetArray: {
  name: '${vnet.vnetName}'
  location: vNetLocations[vnet.vnetName]
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnet.vNetAddressSpace
      ]
    }
    enableDdosProtection: false
    //This is a minimal subnet loop - this keeps the subnets from dropping
    //but temporarily removes the RT/NSG/ServiceEndpoints
    //Note it will probably break subnet delegation
    subnets: [for subnet in vnet.subnets: {
      name: subnet.SubnetName
      properties: {
        addressPrefix: subnet.SubnetAddressSpace
        serviceEndpoints: subnet.serviceEndPoints
        networkSecurityGroup: (contains(subnetNSGOnly, subnet.subnetName) || !contains(specialSubnet, subnet.subnetName)) ? {
          id: resourceId('Microsoft.Network/networkSecurityGroups', '${vnet.vnetName}-${subnet.SubnetName}-nsg')
        } : json('null')
        routeTable: (contains(subnetRTOnly, subnet.subnetName) || !contains(specialSubnet, subnet.subnetName)) ? {
          id: resourceId('Microsoft.Network/routeTables', '${vnet.vnetName}-${subnet.SubnetName}-rt')
        } : json('null')
      }
    }]

  }
  dependsOn: [
    RouteTable
    NSGTable
  ]
  tags: union(tags, {
    'NetworkType' : vnet.NetworkType
  } )
}]
