
@description('Azure region for the Container Apps and Log Analytics resources')
param location string = 'spaincentral'

@description('MongoDB cluster region')
param mongoLocation string = 'francesouth'

@description('API Container App name')
param apiAppName string = 'gtm-api'

@description('IdentityServer Container App name')
param identityServerAppName string = 'gtm-is'

@description('Managed environment name')
param gtmEnvironmentName string

@description('Log Analytics workspace name')
param logAnalyticsWorkspaceName string

@description('MongoDB cluster name')
param mongoClusterName string

@description('API image tag')
param apiImageTag string

@description('IdentityServer image tag')
param identityServerImageTag string

@description('GitHub Container Registry username')
param ghcrUsername string = 'nepeta70'

@secure()
@description('GitHub Container Registry access token')
param ghcrPassword string

@secure()
@description('MongoDB connection string')
param mongoConnectionString string

@secure()
@description('IdentityServer admin password')
param identityServerAdminPassword string

@secure()
@description('IdentityServer user password')
param identityServerUserPassword string

@secure()
@description('Microsoft authentication secret')
param microsoftAuthenticationSecret string

@description('MongoDB administrator username')
param mongoAdministratorLogin string

@secure()
@description('MongoDB administrator password')
param mongoAdministratorPassword string

var apiPort = 53573
var identityServerPort = 5001
var mongoDatabaseName = 'gtmotive-estimate'

var apiUrl = 'https://gtm-api.ashypebble-58493b0b.spaincentral.azurecontainerapps.io'
var identityServerUrl = 'https://gtm-is.salmonforest-d13c5915.spaincentral.azurecontainerapps.io'

resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2026-03-01' = {
  name: logAnalyticsWorkspaceName
  location: location
  properties: {
    sku: {
      name: 'pergb2018'
    }
    retentionInDays: 30
    workspaceCapping: {
      dailyQuotaGb: json('0.05')
    }
    publicNetworkAccessForIngestion: 'Enabled'
    publicNetworkAccessForQuery: 'Enabled'
  }
}

resource gtmEnvironment 'Microsoft.App/managedEnvironments@2026-07-01' = {
  name: gtmEnvironmentName
  location: location
  properties: {
    environmentMode: 'WorkloadProfiles'
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
    zoneRedundant: false
    workloadProfiles: [
      {
        workloadProfileType: 'Consumption'
        name: 'Consumption'
      }
    ]
    publicNetworkAccess: 'Enabled'
  }
}

resource mongoCluster 'Microsoft.DocumentDB/mongoClusters@2026-06-15-preview' = {
  name: mongoClusterName
  location: mongoLocation
  properties: {
    administrator: {
      userName: mongoAdministratorLogin
      password: mongoAdministratorPassword
    }
    serverVersion: '8.0'
    compute: {
      tier: 'Free'
    }
    storage: {
      sizeGb: 32
      type: 'PremiumSSD'
    }
    sharding: {
      shardCount: 1
    }
    highAvailability: {
      targetMode: 'Disabled'
    }
    publicNetworkAccess: 'Enabled'
    authConfig: {
      allowedModes: [
        'NativeAuth'
      ]
    }
    createMode: 'Default'
    networkBypassMode: 'None'
  }
}

resource mongoAzureFirewall 'Microsoft.DocumentDB/mongoClusters/firewallRules@2026-06-15-preview' = {
  parent: mongoCluster
  name: 'AllowAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

resource mongoUser 'Microsoft.DocumentDB/mongoClusters/users@2026-06-15-preview' = {
  parent: mongoCluster
  name: mongoAdministratorLogin
  properties: {}
}

resource apiApp 'Microsoft.App/containerApps@2026-07-01' = {
  name: apiAppName
  location: location
  properties: {
    managedEnvironmentId: gtmEnvironment.id
    environmentId: gtmEnvironment.id
    workloadProfileName: 'Consumption'
    configuration: {
      secrets: [
        {
          name: 'ghcrio-nepeta70'
          value: ghcrPassword
        }
        {
          name: 'mongodb-connection-string'
          value: mongoConnectionString
        }
        {
          name: 'microsoft-provider-authentication-secret'
          value: microsoftAuthenticationSecret
        }
      ]
      activeRevisionsMode: 'Single'
      ingress: {
        external: true
        targetPort: apiPort
        transport: 'Auto'
        allowInsecure: false
        traffic: [
          {
            weight: 100
            latestRevision: true
          }
        ]
      }
      registries: [
        {
          server: 'ghcr.io'
          username: ghcrUsername
          passwordSecretRef: 'ghcrio-nepeta70'
        }
      ]
    }
    template: {
      containers: [
        {
          name: '${apiAppName}-container'
          image: 'ghcr.io/nepeta70/gtm-api:${apiImageTag}'
          env: [
            {
              name: 'MongoDb__ConnectionString'
              secretRef: 'mongodb-connection-string'
            }
            {
              name: 'MongoDb__MongoDbDatabaseName'
              value: mongoDatabaseName
            }
            {
              name: 'ASPNETCORE_ENVIRONMENT'
              value: 'Development'
            }
            {
              name: 'Bus__Provider'
              value: 'InMemory'
            }
            {
              name: 'Bus__DefaultQueueOrTopicName'
              value: 'gtmotive-events'
            }
            {
              name: 'AppSettings__JwtAuthority'
              value: identityServerUrl
            }
            {
              name: 'PathBase'
              value: '/'
            }
            {
              name: 'AllowedHosts'
              value: '*'
            }
            {
              name: 'Swagger__AuthFlow'
              value: 'ClientCredentials'
            }
            {
              name: 'Swagger__EnableTryIt'
              value: 'Yes'
            }
          ]
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          probes: [
            {
              type: 'Liveness'
              tcpSocket: {
                port: apiPort
              }
              periodSeconds: 10
              failureThreshold: 3
              timeoutSeconds: 5
            }
            {
              type: 'Readiness'
              tcpSocket: {
                port: apiPort
              }
              periodSeconds: 5
              failureThreshold: 48
              timeoutSeconds: 5
            }
            {
              type: 'Startup'
              tcpSocket: {
                port: apiPort
              }
              periodSeconds: 1
              failureThreshold: 240
              timeoutSeconds: 3
            }
          ]
        }
      ]
      scale: {
        minReplicas: 0
        maxReplicas: 2
      }
    }
  }
}

resource identityServerApp 'Microsoft.App/containerApps@2026-07-01' = {
  name: identityServerAppName
  location: location
  properties: {
    managedEnvironmentId: gtmEnvironment.id
    environmentId: gtmEnvironment.id
    workloadProfileName: 'Consumption'
    configuration: {
      secrets: [
        {
          name: 'ghcrio-nepeta70'
          value: ghcrPassword
        }
        {
          name: 'is-user-0-pwd'
          value: identityServerAdminPassword
        }
        {
          name: 'is-user-1-pwd'
          value: identityServerUserPassword
        }
      ]
      activeRevisionsMode: 'Single'
      ingress: {
        external: true
        targetPort: identityServerPort
        transport: 'Auto'
        allowInsecure: false
        traffic: [
          {
            weight: 100
            latestRevision: true
          }
        ]
      }
      registries: [
        {
          server: 'ghcr.io'
          username: ghcrUsername
          passwordSecretRef: 'ghcrio-nepeta70'
        }
      ]
    }
    template: {
      containers: [
        {
          name: identityServerAppName
          image: 'ghcr.io/nepeta70/gtm-identityserver:${identityServerImageTag}'
          env: [
            {
              name: 'AllowedHosts'
              value: '*'
            }
            {
              name: 'IdentityServer__RedirectUris__0'
              value: '${apiUrl}/swagger/oauth2-redirect.html'
            }
            {
              name: 'IdentityServer__RedirectUris__1'
              value: '${identityServerUrl}/swagger/oauth2-redirect.html'
            }
            {
              name: 'IdentityServer__AllowedCorsOrigins__0'
              value: apiUrl
            }
            {
              name: 'IdentityServer__AllowedCorsOrigins__1'
              value: identityServerUrl
            }
            {
              name: 'IdentityServer__Users__0__SubjectId'
              value: '8f4d2b1e-0000-4000-8000-000000000001'
            }
            {
              name: 'IdentityServer__Users__0__Username'
              value: 'admin'
            }
            {
              name: 'IdentityServer__Users__0__Roles__0'
              value: 'Admin'
            }
            {
              name: 'IdentityServer__Users__0__Roles__1'
              value: 'User'
            }
            {
              name: 'IdentityServer__Users__1__SubjectId'
              value: '8f4d2b1e-0000-4000-8000-000000000002'
            }
            {
              name: 'IdentityServer__Users__1__Username'
              value: 'user'
            }
            {
              name: 'IdentityServer__Users__1__Roles__0'
              value: 'User'
            }
            {
              name: 'IdentityServer__Users__0__Password'
              secretRef: 'is-user-0-pwd'
            }
            {
              name: 'IdentityServer__Users__1__Password'
              secretRef: 'is-user-1-pwd'
            }
            {
              name: 'ASPNETCORE_ENVIRONMENT'
              value: 'Development'
            }
            {
              name: 'ASPNETCORE_URLS'
              value: 'http://+:5001'
            }
            {
              name: 'IdentityServer__IssuerUri'
              value: identityServerUrl
            }
            {
              name: 'ASPNETCORE_HTTP_PORTS'
              value: '5001'
            }
          ]
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          probes: [
            {
              type: 'Liveness'
              tcpSocket: {
                port: identityServerPort
              }
              periodSeconds: 10
              failureThreshold: 3
              timeoutSeconds: 5
            }
            {
              type: 'Readiness'
              tcpSocket: {
                port: identityServerPort
              }
              periodSeconds: 5
              failureThreshold: 48
              timeoutSeconds: 5
            }
            {
              type: 'Startup'
              tcpSocket: {
                port: identityServerPort
              }
              periodSeconds: 1
              failureThreshold: 240
              timeoutSeconds: 3
            }
          ]
        }
      ]
      scale: {
        minReplicas: 0
        maxReplicas: 2
      }
    }
  }
}

resource apiAuthConfig 'Microsoft.App/containerApps/authConfigs@2026-07-01' = {
  parent: apiApp
  name: 'current'
  properties: {
    platform: {
      enabled: false
    }
    globalValidation: {
      unauthenticatedClientAction: 'RedirectToLoginPage'
      redirectToProvider: 'azureactivedirectory'
    }
    identityProviders: {
      azureActiveDirectory: {
        registration: {
          openIdIssuer: 'https://sts.windows.net/3127aeb8-ea61-43c0-a7ca-c02bf94da2a7/v2.0'
          clientId: 'c5df1583-4ed8-45b6-bef5-2a3e3778cdb0'
          clientSecretSettingName: 'microsoft-provider-authentication-secret'
        }
        validation: {
          allowedAudiences: [
            'api://c5df1583-4ed8-45b6-bef5-2a3e3778cdb0'
          ]
          defaultAuthorizationPolicy: {
            allowedApplications: [
              'c5df1583-4ed8-45b6-bef5-2a3e3778cdb0'
            ]
          }
        }
      }
    }
  }
}
