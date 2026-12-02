// ------------------------------------------------------------
// networkSecurityGroups -
//  The securityRules object is an array of rules
//   [
//     {
//       name: 'default-allow-rdp'
//       properties: {
//         priority: 1010
//         access: 'Allow'
//         direction: 'Inbound'
//         protocol: 'Tcp'
//         sourcePortRange: '*'
//         sourceAddressPrefix: 'VirtualNetwork'
//         destinationAddressPrefix: '*'
//         destinationPortRange: '3389'
//       }
//     }
//   ]
// See
//  https://docs.microsoft.com/en-us/azure/templates/microsoft.network/networksecuritygroups/securityrules?tabs=json#securityrulepropertiesformat-object
// for more information
// ------------------------------------------------------------
param nsgName string
//Must be the same region as the vNet the subnet belongs to
param location string = resourceGroup().location
param secRules array
param tags object = {}

resource nsg  'Microsoft.Network/networkSecurityGroups@2020-06-01' = {
  name: nsgName
  location: location
  properties: {
    securityRules: secRules
  }
  tags: tags
}

output id string = nsg.id
