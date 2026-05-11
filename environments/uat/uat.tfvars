enable_web_app = false
enable_aca     = false
enable_aci     = false
location       = "canadacentral"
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
    name               = "gbc-cb-webapp-uat"
    image_repo         = "cb-webapp"
    port               = 8080
    webapp_subnet_key  = "snet-cb-webapp-uat"
    asp_key            = "gbc-cb-asp-uat"
    restrict_ip_access = true
    connect_to_redis   = false
    connect_to_db      = false

    app_settings = {
      WEBSITES_PORT            = "8080"
      WEBSITE_HEALTHCHECK_PATH = "/"
      APP_ENV                  = "uat"
      CORE_API_URL             = "https://core-api.maudie.staging.saas.tmachine.io/v1/vault-version"
      CORE_API_INSECURE        = "true"
      KAFKA_BOOTSTRAP_HOST     = "bootstrap.oauth.kafka.maudie.staging.saas.tmachine.io"
      KAFKA_BOOTSTRAP_PORT     = "443"
    }
  }
}

# ACA Variables
log_analytics_name = "log-cb-uat-cc"
aca_env_name       = "aca-cb-env-uat"
aca_subnet_key     = "snet-cb-aca-uat"

# ACI Variables (Kafka-aware proxy)
aci_subnet_key         = "snet-cb-aci-uat"
aci_log_analytics_name = "log-cb-uat-cc"

# Key Vault (CB project)
kv_cb_name      = "kv-cb-uat"
aci_use_kv_cert = false   # Flip to true AFTER uploading certs to Key Vault

aci_apps = {
  kafka_proxy = {
    name           = "aci-cb-kafka-proxy-uat"
    container_name = "kafka-proxy"
    image_repo     = "kafka-proxy"
    ports          = [8443, 8082, 8083, 8084, 8085]
    cpu            = 1.0
    memory         = "2.0"
    env_vars = {
      LOG_LEVEL              = "info"
      KAFKA_BOOTSTRAP_HOST   = "bootstrap.oauth.kafka.maudie.staging.saas.tmachine.io"
      KAFKA_BOOTSTRAP_PORT   = "443"
      PROXY_ADVERTISED_HOST  = "abc.generalbank.ca"
      PROXY_BOOTSTRAP_PORT   = "443"
      PROXY_DYNAMIC_MIN_PORT = "8082"
    }
  }
}

# ACA Job Variables
aca_jobs = {
  kafka_demo = {
    name            = "job-cb-kafka-demo"
    image_repo      = "lzone-kafka-tool"
    cpu             = 0.5
    memory          = "1Gi"
    replica_timeout = 600
    env_vars = {
      KAFKA_ENV = "uat"
    }
  }
}

tags = {
  environment = "uat"
  ManagedBy   = "CoreBanking-WebApp"
  owner       = "DTI"
}
project_id = "Project-CoreBanking"
costcenter = "Billing-CoreBanking"
