@description('Azure region for the Container Apps and Log Analytics resources')
param location string

@description('MongoDB cluster region')
param mongoLocation string

@description('API Container App name')
param apiAppName string

@description('IdentityServer Container App name')
param identityServerAppName string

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
param ghcrUsername string

@secure()
@description('GitHub Container Registry access token')
param ghcrPassword string

@secure()
@description('MongoDB connection string')
param mongoConnectionString string

@secure()
@description('Microsoft authentication secret')
param microsoftAuthenticationSecret string

@description('MongoDB administrator username')
param mongoAdministratorLogin string

@secure()
@description('MongoDB administrator password')
param mongoAdministratorPassword string

// ─── API environment variables ────────────────────────────────────────────────
@description('API port')
param apiPort int

@description('MongoDB database name')
param mongoDatabaseName string

@description('ASP.NET Core environment for the API')
param apiAspNetCoreEnvironment string

@description('Message bus provider')
param busProvider string

@description('Message bus namespace name')
param busNamespaceName string

@description('Message bus default queue or topic name')
param busDefaultQueueOrTopicName string

@description('Path base for the API')
param apiPathBase string

@description('Allowed hosts for the API')
param apiAllowedHosts string

@description('Swagger auth flow')
param swaggerAuthFlow string

@description('Swagger enable try-it')
param swaggerEnableTryIt string

// ─── IdentityServer environment variables ────────────────────────────────────

@description('IdentityServer port')
param identityServerPort int

@description('ASP.NET Core environment for IdentityServer')
param identityServerAspNetCoreEnvironment string

@description('Allowed hosts for IdentityServer')
param identityServerAllowedHosts string

@description('IdentityServer admin subject ID')
param identityServerAdminSubjectId string

@description('IdentityServer admin username')
param identityServerAdminUsername string

@description('IdentityServer admin roles (comma-separated)')
param identityServerAdminRoles string

@secure()
@description('IdentityServer admin password')
param identityServerAdminPassword string

@description('IdentityServer user subject ID')
param identityServerUserSubjectId string

@description('IdentityServer username')
param identityServerUsername string

@description('IdentityServer user roles (comma-separated)')
param identityServerUserRoles string

@secure()
@description('IdentityServer user password')
param identityServerUserPassword string

@description('IdentityServer Swagger client secret')
@secure()
param identityServerSwaggerClientSecret string

@description('Microsoft Entra application (client) ID')
param entraClientId string

@description('Microsoft Entra tenant ID')
param entraTenantId string

// ─── Derived values ───────────────────────────────────────────────────────────

var apiUrl = 'https://${apiAppName}.${gtmEnvironment.properties.defaultDomain}'
var identityServerUrl = 'https://${identityServerAppName}.${gtmEnvironment.properties.defaultDomain}'

var identityServerRedirectUrisArray = [
  '${apiUrl}/swagger/oauth2-redirect.html'
  '${identityServerUrl}/swagger/oauth2-redirect.html'
]
var identityServerCorsOriginsArray = [apiUrl, identityServerUrl]
var identityServerAdminRolesArray = split(identityServerAdminRoles, ',')
var identityServerUserRolesArray = split(identityServerUserRoles, ',')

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

@onlyIfNotExists()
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

resource mongoCluster 'Microsoft.DocumentDB/mongoClusters@2026-06-01' = {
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
  }
}

resource mongoAzureFirewall 'Microsoft.DocumentDB/mongoClusters/firewallRules@2026-06-01' = {
  parent: mongoCluster
  name: 'AllowAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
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
              value: apiAspNetCoreEnvironment
            }
            {
              name: 'Bus__Provider'
              value: busProvider
            }
            {
              name: 'Bus__DefaultQueueOrTopicName'
              value: busDefaultQueueOrTopicName
            }
            {
              name: 'AppSettings__JwtAuthority'
              value: identityServerUrl
            }
            {
              name: 'PathBase'
              value: apiPathBase
            }
            {
              name: 'AllowedHosts'
              value: apiAllowedHosts
            }
            {
              name: 'Swagger__AuthFlow'
              value: swaggerAuthFlow
            }
            {
              name: 'Swagger__EnableTryIt'
              value: swaggerEnableTryIt
            }
            { name: 'LOGGING_LOGLEVEL_DEFAULT', value: 'Warning' }
            { name: 'LOGGING_LOGLEVEL_MICROSOFT_ASPNETCORE', value: 'Warning' }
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
        {
          name: 'is-swagger-client-secret'
          value: identityServerSwaggerClientSecret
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
              value: identityServerAllowedHosts
            }
            {
              name: 'IdentityServer__RedirectUris__0'
              value: identityServerRedirectUrisArray[0]
            }
            {
              name: 'IdentityServer__RedirectUris__1'
              value: identityServerRedirectUrisArray[1]
            }
            {
              name: 'IdentityServer__AllowedCorsOrigins__0'
              value: identityServerCorsOriginsArray[0]
            }
            {
              name: 'IdentityServer__AllowedCorsOrigins__1'
              value: identityServerCorsOriginsArray[1]
            }
            {
              name: 'IdentityServer__Users__0__SubjectId'
              value: identityServerAdminSubjectId
            }
            {
              name: 'IdentityServer__Users__0__Username'
              value: identityServerAdminUsername
            }
            {
              name: 'IdentityServer__Users__0__Roles__0'
              value: identityServerAdminRolesArray[0]
            }
            {
              name: 'IdentityServer__Users__0__Roles__1'
              value: identityServerAdminRolesArray[1]
            }
            {
              name: 'IdentityServer__Users__1__SubjectId'
              value: identityServerUserSubjectId
            }
            {
              name: 'IdentityServer__Users__1__Username'
              value: identityServerUsername
            }
            {
              name: 'IdentityServer__Users__1__Roles__0'
              value: identityServerUserRolesArray[0]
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
              value: identityServerAspNetCoreEnvironment
            }
            {
              name: 'ASPNETCORE_URLS'
              value: 'http://+:${string(identityServerPort)}'
            }
            {
              name: 'IdentityServer__IssuerUri'
              value: identityServerUrl
            }
            {
              name: 'ASPNETCORE_HTTP_PORTS'
              value: string(identityServerPort)
            }
            { name: 'LOGGING_LOGLEVEL_DEFAULT', value: 'Warning' }
            { name: 'LOGGING_LOGLEVEL_MICROSOFT_ASPNETCORE', value: 'Warning' }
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
          openIdIssuer: 'https://sts.windows.net/${entraTenantId}/v2.0'
          clientId: entraClientId
          clientSecretSettingName: 'microsoft-provider-authentication-secret'
        }
        validation: {
          allowedAudiences: [
            'api://${entraClientId}'
          ]
          defaultAuthorizationPolicy: {
            allowedApplications: [
              entraClientId
            ]
          }
        }
      }
    }
  }
}

resource serviceBus 'Microsoft.ServiceBus/namespaces@2026-01-01' = if (busProvider == 'Azure') {
  name: busNamespaceName
  location: location
  sku: {
    name: 'Basic'
    tier: 'Basic'
  }
}

resource serviceBusQueue 'Microsoft.ServiceBus/namespaces/queues@2026-01-01' = if (busProvider == 'Azure') {
  parent: serviceBus
  name: busDefaultQueueOrTopicName
}
