enable_web_app   = false
enable_aca       = false
enable_aci       = true
enable_saga_demo = true
location         = "canadacentral"
allowed_gbc_source_cidrs = [
  "184.70.68.58/32",
  "173.183.145.107/32",
  "208.118.104.196/30",
  "208.118.104.200/30",
  "208.118.104.204/31",
  "208.118.104.206/32"
]

# WebApp
container_apps = {
  cb_webapp = {
    name               = "gbc-cb-webapp-dev"
    image_repo         = "cb-webapp"
    port               = 8080
    webapp_subnet_key  = "snet-cb-webapp-dev"
    asp_key            = "gbc-cb-asp-dev"
    restrict_ip_access = true
    connect_to_redis   = false
    connect_to_db      = false

    app_settings = {
      WEBSITES_PORT            = "8080"
      WEBSITE_HEALTHCHECK_PATH = "/"
      APP_ENV                  = "dev"
      CORE_API_URL             = "https://core-api.maudie.staging.saas.tmachine.io/v1/vault-version"
      CORE_API_INSECURE        = "true"
      KAFKA_BOOTSTRAP_HOST     = "bootstrap.oauth.kafka.maudie.staging.saas.tmachine.io"
      KAFKA_BOOTSTRAP_PORT     = "443"
    }
  }
}

# ACA Variables
log_analytics_name = "log-cb-dev-cc"
aca_env_name       = "aca-cb-env-dev"
aca_subnet_key     = "snet-cb-aca-dev"

aca_apps = {}

# ACI Variables (Kafka-aware proxy)
aci_subnet_key         = "snet-cb-aci-dev"
aci_log_analytics_name = "log-cb-dev-cc"

# Key Vault (CB project)
kv_cb_name      = "kv-cb-dev"
aci_use_kv_cert = true # Flip to true AFTER uploading certs to Key Vault

aci_apps = {
  kafka_proxy_node1 = {
    name           = "aci-cb-kafka-proxy-node1-dev"
    container_name = "kafka-proxy"
    image_repo     = "kafka-proxy"
    ports          = [8443, 8082, 8083, 8084, 8085]
    cpu            = 1.0
    memory         = "2.0"
    env_vars = {
      LOG_LEVEL             = "info"
      PROXY_ADVERTISED_HOST = "tm-kafka-proxy-dev.generalbank.ca"       # main shared hostname — what Kafka clients see
      DNS_ZONE_NAME         = "node1.tm-kafka-proxy-dev.generalbank.ca" # node-specific — where this container registers its own IP
      # DNS_RESOURCE_GROUP is auto-injected by Terraform from remote state
    }
  }

  kafka_proxy_node2 = {
    name           = "aci-cb-kafka-proxy-node2-dev"
    container_name = "kafka-proxy"
    image_repo     = "kafka-proxy"
    ports          = [8443, 8082, 8083, 8084, 8085]
    cpu            = 1.0
    memory         = "2.0"
    env_vars = {
      LOG_LEVEL             = "info"
      PROXY_ADVERTISED_HOST = "tm-kafka-proxy-dev.generalbank.ca"       # main shared hostname — what Kafka clients see
      DNS_ZONE_NAME         = "node2.tm-kafka-proxy-dev.generalbank.ca" # node-specific — where this container registers its own IP
      # DNS_RESOURCE_GROUP is auto-injected by Terraform from remote state
    }
  }
}

# Kafka Proxy Dynamic DNS
kafka_proxy_node1_domain_name = "node1.tm-kafka-proxy-dev.generalbank.ca"
kafka_proxy_node2_domain_name = "node2.tm-kafka-proxy-dev.generalbank.ca"
kafka_proxy_initial_ip        = "10.21.0.1"

## ACA Job Variables
#aca_jobs = {
#  kafka_demo = {
#    name            = "job-cb-kafka-demo"
#    image_repo      = "lzone-kafka-tool"
#    cpu             = 0.5
#    memory          = "1Gi"
#    replica_timeout = 600
#    env_vars = {
#      KAFKA_ENV = "dev"
#    }
#  }
#}

# ---------------------------------------------------------------------------
# SAGA Demo (Durable Functions + DTS)
# ---------------------------------------------------------------------------
saga_sb_namespace_name    = "sb-esb-saga-dev"
saga_sb_sku               = "Standard"
saga_storage_account_name = "stesbsagadev001" # must be globally unique, lowercase alphanumeric only
saga_app_insights_name    = "appi-esb-saga-dev"

saga_queues = {
  saga_trigger = {
    name               = "saga-trigger-queue"
    max_delivery_count = 10
    default_ttl        = "P14D"
    lock_duration      = "PT5M" # 5 min — allows orchestrator time to process
  }
}

# DTS + Function App
saga_dts_name          = "dts-esb-saga-dev"
saga_task_hub_name     = "saga-demo-hub"
saga_function_app_name = "func-esb-saga-dev" # globally unique
saga_service_plan_name = "asp-esb-saga-dev"
saga_pe_subnet_key     = "snet-privatelink-dev" # For Private Endpoints
saga_func_subnet_key   = "snet-cb-aca-dev"      # For Flex Consumption Compute

# Tags for ACI / ACA / shared resources (CoreBanking project)
tags = {
  environment = "dev"
  ManagedBy   = "CoreBanking-WebApp"
  owner       = "DTI"
}
project_id = "Project-CoreBanking"
costcenter = "Billing-CoreBanking"

# Tags for SAGA / ESB demo resources (separate billing)
saga_project_id = "Project-ESB"
saga_costcenter = "Billing-ESB"

# APIM — SAGA trigger gateway
# Name must be globally unique; set to "" to skip APIM deployment.
saga_apim_name            = "apim-esb-saga-dev"
saga_apim_publisher_name  = "General Bank of Canada"
saga_apim_publisher_email = "kchan@generalbank.ca"
saga_apim_sku             = "Consumption_0"

# Security — Level 2: restrict callers to GBC office IPs (reuses allowed_gbc_source_cidrs)
# Callers also need a valid subscription key (subscription_required = true by default).
# To add Level 3 (Azure AD JWT), set saga_apim_azure_ad_tenant_id + saga_apim_azure_ad_audience.
saga_apim_allowed_cidrs = [
  "184.70.68.58/32",
  "173.183.145.107/32",
  "208.118.104.196/30",
  "208.118.104.200/30",
  "208.118.104.204/31",
  "208.118.104.206/32"
]
