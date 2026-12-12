data "azurerm_client_config" "current" {}

resource "random_string" "sfx" {
  length  = 5
  upper   = false
  special = false
}

resource "random_password" "p" {
  for_each    = toset(["postgres", "django"])
  length      = 28
  special     = false
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
}

locals {
  sfx  = random_string.sfx.result
  tags = { Project = "python-temporal-agent-ops", Ephemeral = "true", ManagedBy = "terraform", Owner = "alvieirvansyah" }
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-python-temporal-agent-ops"
  location = var.location
  tags     = local.tags
}

# ---------- observability ----------
resource "azurerm_log_analytics_workspace" "law" {
  name                = "law-tao-${local.sfx}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30 # lowest value this SKU accepts; the workspace is destroyed with the group
  tags                = local.tags
}

resource "azurerm_application_insights" "ai" {
  name                = "appi-tao-${local.sfx}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  workspace_id        = azurerm_log_analytics_workspace.law.id
  application_type    = "web"
  retention_in_days   = 30
  tags                = local.tags
}

# ---------- network: data stores stay private ----------
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-tao"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  address_space       = ["10.80.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "apps" {
  name                 = "snet-apps"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.80.0.0/23"]
  delegation {
    name = "aca"
    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_subnet" "pg" {
  name                 = "snet-postgres"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.80.2.0/28"]
  lifecycle {
    ignore_changes = [service_endpoints] # Azure adds Microsoft.Storage for the Postgres server
  }
  delegation {
    name = "pg"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_subnet" "pe" {
  name                 = "snet-private-endpoints"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.80.3.0/28"]
}

resource "azurerm_private_dns_zone" "pg" {
  name                = "tao-${local.sfx}.private.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "pg" {
  name                  = "pg-link"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.pg.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  tags                  = local.tags
}

resource "azurerm_private_dns_zone" "redis" {
  name                = "privatelink.redis.cache.windows.net"
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "redis" {
  name                  = "redis-link"
  resource_group_name   = azurerm_resource_group.rg.name
  private_dns_zone_name = azurerm_private_dns_zone.redis.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  tags                  = local.tags
}

# ---------- PostgreSQL Flexible Server (private, logical replication on) ----------
resource "azurerm_postgresql_flexible_server" "pg" {
  name                          = "psql-tao-${local.sfx}"
  resource_group_name           = azurerm_resource_group.rg.name
  location                      = var.location
  version                       = "16"
  sku_name                      = "GP_Standard_D2ds_v4" # B1ms is refused in southeastasia for this subscription
  storage_mb                    = 32768
  backup_retention_days         = 7
  geo_redundant_backup_enabled  = false
  delegated_subnet_id           = azurerm_subnet.pg.id
  private_dns_zone_id           = azurerm_private_dns_zone.pg.id
  public_network_access_enabled = false
  administrator_login           = "agentops"
  administrator_password        = random_password.p["postgres"].result
  tags                          = local.tags
  depends_on                    = [azurerm_private_dns_zone_virtual_network_link.pg]
  lifecycle {
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_configuration" "cfg" {
  for_each = {
    wal_level                = "logical"   # change data capture (test_decoding slot)
    require_secure_transport = "off"       # private VNet only; Temporal's auto-setup image connects without TLS
    "azure.extensions"       = "BTREE_GIN" # Temporal visibility schema creates this extension
  }
  name      = each.key
  server_id = azurerm_postgresql_flexible_server.pg.id
  value     = each.value
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  name      = "agentops"
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# ---------- Azure Cache for Redis (Basic C0, private endpoint, TLS) ----------
resource "azurerm_redis_cache" "redis" {
  name                          = "redis-tao-${local.sfx}"
  resource_group_name           = azurerm_resource_group.rg.name
  location                      = var.location
  capacity                      = 0
  family                        = "C"
  sku_name                      = "Basic"
  minimum_tls_version           = "1.2"
  non_ssl_port_enabled          = false
  public_network_access_enabled = false
  tags                          = local.tags
}

resource "azurerm_private_endpoint" "redis" {
  name                = "pe-redis-tao"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  subnet_id           = azurerm_subnet.pe.id
  tags                = local.tags
  private_service_connection {
    name                           = "redis"
    private_connection_resource_id = azurerm_redis_cache.redis.id
    subresource_names              = ["redisCache"]
    is_manual_connection           = false
  }
  private_dns_zone_group {
    name                 = "redis"
    private_dns_zone_ids = [azurerm_private_dns_zone.redis.id]
  }
}

# ---------- registry, identity, vault ----------
resource "azurerm_container_registry" "acr" {
  name                = "acrtao${local.sfx}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = local.tags
}

resource "azurerm_user_assigned_identity" "apps" {
  name                = "id-tao-apps"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  tags                = local.tags
}

resource "azurerm_role_assignment" "acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.apps.principal_id
}

resource "azurerm_key_vault" "kv" {
  name                       = "kv-tao-${local.sfx}"
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = false
  soft_delete_retention_days = 7
  tags                       = local.tags
}

resource "azurerm_role_assignment" "kv_deployer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_role_assignment" "kv_apps" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.apps.principal_id
}

resource "time_sleep" "rbac" { # role assignments take a while to reach the data plane
  create_duration = "60s"
  depends_on      = [azurerm_role_assignment.kv_deployer, azurerm_role_assignment.kv_apps, azurerm_role_assignment.acr_pull]
}

locals {
  secrets = {
    "postgres-password" = random_password.p["postgres"].result
    "django-secret-key" = random_password.p["django"].result
    "redis-url"         = "rediss://:${urlencode(azurerm_redis_cache.redis.primary_access_key)}@${azurerm_redis_cache.redis.hostname}:6380/0?ssl_cert_reqs=required"
    "appinsights-cs"    = azurerm_application_insights.ai.connection_string
  }
}

resource "azurerm_key_vault_secret" "s" {
  for_each     = nonsensitive(toset(keys(local.secrets)))
  name         = each.key
  value        = local.secrets[each.key]
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [time_sleep.rbac]
}

# ---------- Container Apps environment (consumption, in the VNet) ----------
resource "azurerm_container_app_environment" "env" {
  name                       = "cae-tao"
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.location
  log_analytics_workspace_id = azurerm_log_analytics_workspace.law.id
  infrastructure_subnet_id   = azurerm_subnet.apps.id
  tags                       = local.tags
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
  lifecycle {
    ignore_changes = [infrastructure_resource_group_name]
  }
}
