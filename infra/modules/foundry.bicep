@description('Name of the Foundry (Cognitive Services) account')
param accountName string

@description('Azure region')
param location string

@description('Foundry project name')
param projectName string

@description('SKU for the Cognitive Services account')
param sku string = 'S0'

@description('Disable public network access (set to Disabled for PE-only access)')
@allowed(['Enabled', 'Disabled'])
param publicNetworkAccess string = 'Disabled'

@description('Log Analytics workspace resource ID for diagnostics (empty to skip)')
param logAnalyticsWorkspaceId string = ''

resource foundryAccount 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: accountName
  location: location
  kind: 'AIServices'
  sku: {
    name: sku
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publicNetworkAccess: publicNetworkAccess
    customSubDomainName: accountName
    networkAcls: {
      defaultAction: publicNetworkAccess == 'Disabled' ? 'Deny' : 'Allow'
    }
    apiProperties: {}
  }
}

// Foundry project (deployed as a sub-resource)
resource project 'Microsoft.CognitiveServices/accounts/projects@2024-10-01' = {
  parent: foundryAccount
  name: projectName
  location: location
  kind: 'AIServices'
  sku: {
    name: sku
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {}
}

resource foundryDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' =
  if (!empty(logAnalyticsWorkspaceId)) {
    name: '${accountName}-diagnostics'
    scope: foundryAccount
    properties: {
      workspaceId: logAnalyticsWorkspaceId
      logs: [
        { category: 'Audit', enabled: true }
        { category: 'RequestResponse', enabled: true }
      ]
      metrics: [
        { category: 'AllMetrics', enabled: true }
      ]
    }
  }

output accountId string = foundryAccount.id
output accountName string = foundryAccount.name
output accountEndpoint string = foundryAccount.properties.endpoint
output principalId string = foundryAccount.identity.principalId
output projectId string = project.id
output projectName string = project.name
