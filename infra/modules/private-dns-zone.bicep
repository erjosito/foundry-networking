@description('Private DNS zone name (e.g. privatelink.cognitiveservices.azure.com)')
param zoneName string

@description('VNet resource IDs to link the DNS zone to')
param vnetIds array

@description('Resource name prefix for VNet links')
param linkPrefix string

resource dnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: zoneName
  location: 'global'
}

resource vnetLinks 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = [
  for (vnetId, i) in vnetIds: {
    parent: dnsZone
    name: '${linkPrefix}-link-${i}'
    location: 'global'
    properties: {
      virtualNetwork: { id: vnetId }
      registrationEnabled: false
    }
  }
]

output id string = dnsZone.id
output name string = dnsZone.name
