@description('AI Search service name (globally unique)')
param name string

@description('Azure region')
param location string

@description('AI Search SKU')
@allowed(['basic', 'standard', 'standard2', 'standard3'])
param sku string = 'basic'

@description('Disable public network access')
param disablePublicAccess bool = true

@description('Log Analytics workspace resource ID for diagnostics (empty to skip)')
param logAnalyticsWorkspaceId string = ''

resource searchService 'Microsoft.Search/searchServices@2024-03-01-preview' = {
  name: name
  location: location
  sku: {
    name: sku
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    hostingMode: 'default'
    partitionCount: 1
    replicaCount: 1
    publicNetworkAccess: disablePublicAccess ? 'disabled' : 'enabled'
  }
}

resource searchDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' =
  if (!empty(logAnalyticsWorkspaceId)) {
    name: '${name}-diagnostics'
    scope: searchService
    properties: {
      workspaceId: logAnalyticsWorkspaceId
      logs: [
        { category: 'OperationLogs', enabled: true }
      ]
      metrics: [
        { category: 'AllMetrics', enabled: true }
      ]
    }
  }

output id string = searchService.id
output name string = searchService.name
