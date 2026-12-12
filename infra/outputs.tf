output "acr_name" { value = azurerm_container_registry.acr.name }
output "acr_login_server" { value = azurerm_container_registry.acr.login_server }
output "postgres_fqdn" { value = azurerm_postgresql_flexible_server.pg.fqdn }
output "redis_host" { value = azurerm_redis_cache.redis.hostname }
output "key_vault" { value = azurerm_key_vault.kv.name }
output "app_insights" { value = azurerm_application_insights.ai.name }
output "console_url" {
  value = var.deploy_apps ? "https://${azurerm_container_app.app["console"].ingress[0].fqdn}" : ""
}
output "temporal_ui_url" {
  value = var.deploy_apps ? "https://${azurerm_container_app.app["temporal-ui"].ingress[0].fqdn}" : ""
}
output "tools_url" {
  value = var.deploy_apps ? "https://${azurerm_container_app.app["tools"].ingress[0].fqdn}" : ""
}
