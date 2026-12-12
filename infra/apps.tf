# Container apps (second apply, after the images are in ACR). Apps reach each other by name inside the
# environment: http://api, http://tools, temporal:7233 (TCP ingress).
locals {
  acr = azurerm_container_registry.acr.login_server
  py_env = [
    { name = "POSTGRES_HOST", value = azurerm_postgresql_flexible_server.pg.fqdn },
    { name = "POSTGRES_DB", value = "agentops" },
    { name = "POSTGRES_USER", value = "agentops" },
    { name = "POSTGRES_SSLMODE", value = "prefer" },
    { name = "POSTGRES_PASSWORD", secret = "postgres-password" },
    { name = "REDIS_URL", secret = "redis-url" },
    { name = "DJANGO_SECRET_KEY", secret = "django-secret-key" },
    { name = "APPLICATIONINSIGHTS_CONNECTION_STRING", secret = "appinsights-cs" },
    { name = "TEMPORAL_ADDRESS", value = "temporal:7233" },
    { name = "TEMPORAL_TASK_QUEUE", value = "agent-tasks" },
    { name = "TOOLS_URL", value = "http://tools" },
    { name = "API_URL", value = "http://api" },
  ]
  apps = {
    temporal = {
      image   = "${local.acr}/temporalio/auto-setup:1.29.7", cpu = 0.5, memory = "1Gi", min = 1, command = null
      ingress = { external = false, port = 7233, transport = "tcp" }
      env = [
        { name = "DB", value = "postgres12" },
        { name = "DB_PORT", value = "5432" },
        { name = "POSTGRES_SEEDS", value = azurerm_postgresql_flexible_server.pg.fqdn },
        { name = "POSTGRES_USER", value = "agentops" },
        { name = "POSTGRES_PWD", secret = "postgres-password" },
        { name = "BIND_ON_IP", value = "0.0.0.0" },
        { name = "TEMPORAL_BROADCAST_ADDRESS", value = "127.0.0.1" },
      ]
    }
    temporal-ui = {
      image   = "${local.acr}/temporalio/ui:2.60.1", cpu = 0.25, memory = "0.5Gi", min = 1, command = null
      ingress = { external = true, port = 8080, transport = "auto" }
      env     = [{ name = "TEMPORAL_ADDRESS", value = "temporal:7233" }]
    }
    api = {
      image   = "${local.acr}/tao/app:${var.image_tag}", cpu = 0.5, memory = "1Gi", min = 0
      command = ["sh", "-c", "python manage.py migrate --noinput && exec gunicorn agentops.wsgi -b 0.0.0.0:8000 -w 2 --timeout 60"]
      ingress = { external = false, port = 8000, transport = "auto" }
      env     = concat(local.py_env, [{ name = "OTEL_SERVICE_NAME", value = "api" }])
    }
    tools = {
      image   = "${local.acr}/tao/app:${var.image_tag}", cpu = 0.5, memory = "1Gi", min = 0
      command = ["uvicorn", "tools.main:app", "--host", "0.0.0.0", "--port", "8001", "--no-access-log"]
      ingress = { external = true, port = 8001, transport = "auto" } # public so the proof script can call /plan
      env     = concat(local.py_env, [{ name = "OTEL_SERVICE_NAME", value = "tools" }])
    }
    celery = {
      image   = "${local.acr}/tao/app:${var.image_tag}", cpu = 0.5, memory = "1Gi", min = 1
      command = ["celery", "-A", "agentops", "worker", "-l", "info", "--concurrency", "2"]
      ingress = null
      env     = concat(local.py_env, [{ name = "OTEL_SERVICE_NAME", value = "celery" }])
    }
    cdc = {
      image   = "${local.acr}/tao/app:${var.image_tag}", cpu = 0.25, memory = "0.5Gi", min = 1
      command = ["python", "-m", "cdc.consumer"]
      ingress = null
      env = concat(local.py_env, [
        { name = "OTEL_SERVICE_NAME", value = "cdc" },
        # the psycopg2 auto-instrumentation wraps cursors and breaks the replication connection
        { name = "OTEL_PYTHON_DISABLED_INSTRUMENTATIONS", value = "psycopg2" },
      ])
    }
    worker = {
      image   = "${local.acr}/tao/worker:${var.image_tag}", cpu = 1, memory = "2Gi", min = 1, command = null
      ingress = null
      env = concat(local.py_env, [
        { name = "OTEL_SERVICE_NAME", value = "worker" },
        { name = "STEP_DELAY_SECONDS", value = tostring(var.step_delay_seconds) },
      ])
    }
    console = {
      image   = "${local.acr}/tao/console:${var.image_tag}", cpu = 0.25, memory = "0.5Gi", min = 0, command = null
      ingress = { external = true, port = 80, transport = "auto" }
      # nginx's resolver ignores DNS search suffixes, so it needs the API's internal FQDN
      env = [
        { name = "API_UPSTREAM", value = "http://api.internal.${azurerm_container_app_environment.env.default_domain}" },
        { name = "API_HOST", value = "api.internal.${azurerm_container_app_environment.env.default_domain}" },
      ]
    }
  }
}

resource "azurerm_container_app" "app" {
  for_each                     = var.deploy_apps ? toset(keys(local.apps)) : toset([])
  name                         = each.key
  resource_group_name          = azurerm_resource_group.rg.name
  container_app_environment_id = azurerm_container_app_environment.env.id
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = local.tags
  depends_on                   = [azurerm_key_vault_secret.s, azurerm_postgresql_flexible_server_configuration.cfg, azurerm_private_endpoint.redis]

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.apps.id]
  }
  registry {
    server   = local.acr
    identity = azurerm_user_assigned_identity.apps.id
  }
  dynamic "secret" {
    for_each = toset([for e in local.apps[each.key].env : e.secret if try(e.secret, null) != null])
    content {
      name                = secret.value
      key_vault_secret_id = azurerm_key_vault_secret.s[secret.value].versionless_id
      identity            = azurerm_user_assigned_identity.apps.id
    }
  }
  dynamic "ingress" {
    for_each = local.apps[each.key].ingress == null ? [] : [local.apps[each.key].ingress]
    content {
      external_enabled = ingress.value.external
      # plain http://api and http://tools between apps inside the environment
      allow_insecure_connections = ingress.value.transport != "tcp"
      target_port                = ingress.value.port
      exposed_port               = ingress.value.transport == "tcp" ? ingress.value.port : null
      transport                  = ingress.value.transport
      traffic_weight {
        latest_revision = true
        percentage      = 100
      }
    }
  }
  template {
    min_replicas = local.apps[each.key].min
    max_replicas = 1
    container {
      name    = each.key
      image   = local.apps[each.key].image
      cpu     = local.apps[each.key].cpu
      memory  = local.apps[each.key].memory
      command = local.apps[each.key].command
      dynamic "env" {
        for_each = local.apps[each.key].env
        content {
          name        = env.value.name
          value       = try(env.value.value, null)
          secret_name = try(env.value.secret, null)
        }
      }
    }
  }
}
