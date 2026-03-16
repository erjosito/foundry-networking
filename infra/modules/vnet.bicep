@description('Name of the VNet')
param name string

@description('Azure region')
param location string

@description('VNet address space CIDR')
param addressPrefix string

@description('Agent subnet address prefix (delegated to Microsoft.App/environments, minimum /27)')
param agentSubnetPrefix string

@description('Private endpoint subnet address prefix')
param peSubnetPrefix string

@description('Bastion subnet address prefix (must be named AzureBastionSubnet, minimum /26)')
param bastionSubnetPrefix string = ''

@description('Deploy a NAT Gateway for outbound internet from the agent subnet')
param deployNatGateway bool = true

// ── NAT Gateway (provides outbound internet for Agent compute) ───────────────

resource natPublicIp 'Microsoft.Network/publicIPAddresses@2024-03-01' = if (deployNatGateway) {
  name: '${name}-nat-pip'
  location: location
  sku: { name: 'Standard' }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource natGateway 'Microsoft.Network/natGateways@2024-03-01' = if (deployNatGateway) {
  name: '${name}-nat'
  location: location
  sku: { name: 'Standard' }
  properties: {
    idleTimeoutInMinutes: 4
    publicIpAddresses: [{ id: natPublicIp.id }]
  }
}

// ── VNet ──────────────────────────────────────────────────────────────────────

var baseSubnets = [
  {
    name: 'snet-agent'
    properties: {
      addressPrefix: agentSubnetPrefix
      natGateway: deployNatGateway ? { id: natGateway.id } : null
      delegations: [
        {
          name: 'Microsoft.App.environments'
          properties: {
            serviceName: 'Microsoft.App/environments'
          }
        }
      ]
    }
  }
  {
    name: 'snet-pe'
    properties: {
      addressPrefix: peSubnetPrefix
      privateEndpointNetworkPolicies: 'Disabled'
    }
  }
]

var bastionSubnet = !empty(bastionSubnetPrefix) ? [
  {
    name: 'AzureBastionSubnet'
    properties: {
      addressPrefix: bastionSubnetPrefix
    }
  }
] : []

resource vnet 'Microsoft.Network/virtualNetworks@2024-03-01' = {
  name: name
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [addressPrefix]
    }
    subnets: concat(baseSubnets, bastionSubnet)
  }
}

output id string = vnet.id
output name string = vnet.name
output agentSubnetId string = vnet.properties.subnets[0].id
output peSubnetId string = vnet.properties.subnets[1].id
output bastionSubnetId string = !empty(bastionSubnetPrefix) ? vnet.properties.subnets[2].id : ''
