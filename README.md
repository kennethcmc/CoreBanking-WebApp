# CoreBanking WebApp — Application Platform

Infrastructure-as-Code and application code for the CoreBanking application tier, deployed on Azure using Terraform and Azure DevOps Pipelines.

This repo owns the **application layer** on top of the Thought Machine core banking platform. It manages three coexisting stacks: a Kafka-aware proxy, a SAGA orchestration demo, and the CoreBanking web app. All shared landing-zone infrastructure (VNets, subnets, ACR) is consumed from the [Terraform-Landing-Zone](../Terraform-Landing-Zone) repo via remote state.

---

## Architecture overview

```
 External / Snowflake SPCS
        │
        │  PrivateLink + AppGateway (Layer 4)
        ▼
┌────────────────────┐        ┌────────────────────────────────────┐
│  kafka-proxy       │        │  CoreBanking Web App               │
│  (ACI)             │        │  (Azure App Service)               │
│  • TLS termination │        │  • Calls Thought Machine Core API  │
│  • Metadata rewrite│        │  • Connects to Kafka               │
│  • DNS self-reg.   │        └────────────────────────────────────┘
└────────────────────┘
        │                    ┌────────────────────────────────────┐
        │  PSC + Private DNS │  SAGA Demo                         │
        ▼                    │  (Durable Functions + DTS)         │
 Thought Machine             │  Service Bus → Orchestrator        │
 Managed Kafka               │  → Tasks A / B / C                 │
 (Google PSC)                │  → Compensation on failure         │
                             └────────────────────────────────────┘
```

All inter-service communication uses **Managed Identity** (no connection strings, no SAS keys). All storage is **private-endpoint only**.

---

## Repository structure

```
.
├── app/
│   ├── kafka-proxy/                # Kafka-aware TLS proxy (grepplabs/kafka-proxy)
│   │   ├── Dockerfile              # Multi-stage: Go build + curl/jq runtime
│   │   ├── entrypoint.sh           # Self-registers DNS on boot, then starts proxy
│   │   └── ReadMe.txt              # TLS cert upload guide (Key Vault)
│   │
│   └── saga-demo-function/         # SAGA pattern demo (Python Durable Functions)
│       ├── function_app.py         # All 8 functions: starter, orchestrator, activities, compensations
│       ├── host.json               # DTS backend config
│       ├── requirements.txt        # Python dependencies
│       ├── local.settings.json.sample  # Template for local dev (gitignored real file)
│       └── README.md               # Test guide — all 6 scenarios with commands
│
├── modules/                        # Reusable Terraform modules
│   ├── container-app/              # Azure Container Apps (ACA)
│   ├── container-app-job/          # Azure Container App Jobs
│   ├── container-instance/         # Azure Container Instances (ACI) — multi-port
│   ├── durable-task-scheduler/     # DTS + Task Hub (via AzAPI — not yet in azurerm)
│   ├── function-app-flex-python/   # Flex Consumption Function App (Python)
│   ├── key-vault/                  # Azure Key Vault (RBAC auth, purge protection)
│   ├── private-dns/                # Private DNS Zone — wildcard record (ACA)
│   ├── private-dns-dynamic/        # Private DNS Zone — exact-match record (Kafka proxy)
│   ├── service-bus/                # Service Bus namespace + queues
│   └── web-app/                    # Azure App Service (Linux, Docker)
│
├── environments/
│   ├── dev/                        # Dev environment Terraform root
│   │   ├── main.tf                 # All stacks wired together
│   │   ├── variables.tf            # Input variable definitions
│   │   ├── dev.tfvars              # Dev-specific values
│   │   ├── providers.tf            # azurerm + azapi provider config
│   │   ├── versions.tf             # Terraform + provider version pins
│   │   └── backend-dev.conf        # Remote state config (Azure AD auth)
│   │
│   └── uat/                        # UAT environment (mirrors dev; SAGA not yet promoted)
│       ├── main.tf
│       ├── variables.tf
│       ├── uat.tfvars
│       ├── providers.tf
│       ├── versions.tf
│       └── backend-uat.conf
│
├── azure-pipelines-webapp.yml      # CI/CD pipeline (build + plan + apply + deploy)
├── azure-pipelines-renovate.yml    # Renovate dependency update pipeline
├── .gitattributes                  # Enforces LF line endings (prevents CRLF on Windows)
└── .gitignore
```

---

## Stacks

### 1. Kafka-aware Proxy (`app/kafka-proxy`)

Solves the metadata-rewriting problem for Snowflake SPCS connecting to Thought Machine's managed Kafka.

| Item | Detail |
|---|---|
| **Runtime** | `grepplabs/kafka-proxy v0.4.3`, built from source in Docker multi-stage build |
| **Compute** | Azure Container Instances (ACI) — multi-port support (max 5 ports) |
| **Ports** | 8443 (bootstrap), 8082–8085 (brokers) |
| **TLS** | Wildcard cert (`*.generalbank.ca`) from Key Vault secret volume mount |
| **Auth model** | SASL OAUTHBEARER pass-through — Snowflake holds credentials, proxy rewrites only |
| **DNS** | Two nodes — each self-registers its IP to its own private DNS zone on boot via Managed Identity + Azure REST API (`node1.tm-kafka-proxy-<env>.generalbank.ca`, `node2.tm-kafka-proxy-<env>.generalbank.ca`). AppGW backend pool targets both zones independently for HA. |
| **Networking** | ACI subnet (`snet-cb-aci-<env>`), AppGateway Layer 4 → PrivateLink → ACI (two nodes) |
| **Key Vault** | `kv-cb-<env>` stores `kafka-proxy-cert` and `kafka-proxy-key` |

**TLS cert upload (one-time per environment):**
```bash
# Upload cert and key to Key Vault
az keyvault secret set --vault-name kv-cb-dev --name kafka-proxy-cert --file /path/to/wildcard.crt --encoding ascii
az keyvault secret set --vault-name kv-cb-dev --name kafka-proxy-key  --file /path/to/wildcard.key --encoding ascii

# Then set aci_use_kv_cert = true in dev.tfvars and re-run the pipeline
```

---

### 2. SAGA Demo (`app/saga-demo-function`)

Proof-of-concept for replacing the legacy `ESB_Test` stack (Logic App + Function + Service Bus + Event Grid, ~$380/month) with Azure Durable Functions + Durable Task Scheduler.

| Item | Detail |
|---|---|
| **Language** | Python 3.11, v2 programming model |
| **Compute** | Flex Consumption (FC1) — pay-per-execution |
| **State backend** | Durable Task Scheduler (DTS) — managed, includes Task Hub Dashboard |
| **Trigger** | Service Bus queue (`saga-trigger-queue`) |
| **Pattern** | SAGA compensation — Task A → B → C, reverse-order rollback on failure |
| **Observability** | DTS Task Hub Dashboard + Application Insights |
| **Auth** | Managed Identity for Service Bus, DTS, and Storage — no SAS keys |
| **Status** | Deployed in dev; all 6 test scenarios validated |

**Send a test message:**
```bash
az servicebus queue send \
  --namespace-name sb-esb-saga-dev \
  --queue-name saga-trigger-queue \
  --body '{"transaction_id": "txn-001"}'
```

See [`app/saga-demo-function/README.md`](app/saga-demo-function/README.md) for the full test matrix (success, fail-at-A/B/C, pause, retry scenarios).

---

## Pipeline

### `azure-pipelines-webapp.yml`

Single pipeline handling all stacks. Triggered on push to `dev`, `uat`, `main` branches when `azure-pipelines-webapp.yml`, `environments/**`, or `app/**` changes.

```
Build stage
├─ Calculate content-hash tags (git tree hash per app folder)
├─ Check ACR for existing kafka-proxy image tag → skip if found
├─ Check Function App's `deploymentHash` tag → skip SAGA zip if unchanged
├─ Build kafka-proxy Docker image (if hash changed)
├─ Package saga-demo-function.zip (if hash changed)
└─ Publish zip as pipeline artifact

Plan stage
└─ terraform init + plan → publishes plan file as artifact

Apply stage  (requires approval gate)
└─ terraform apply (uses approved plan)

DeploySagaFunction stage  (runs only if SAGA code changed)
├─ Download zip artifact
├─ az functionapp deployment source config-zip
├─ Poll az functionapp function list until 8 functions registered
├─ az tag update --operation merge --tags deploymentHash=<hash>
└─ az functionapp restart
```

**Skip-if-unchanged logic:**
- Docker images: checked against ACR tag `v-<10-char-git-hash>`
- SAGA function zip: checked against `deploymentHash` tag on the Function App resource
- Terraform: always runs plan; apply only if plan shows changes (normal Terraform behavior)

---

## Terraform modules reference

| Module | Purpose | Key inputs |
|---|---|---|
| `container-app` | ACA app | `image`, `target_port`, `env_vars`, `min/max_replicas` |
| `container-app-job` | ACA job | `image`, `trigger_type`, `replica_timeout` |
| `container-instance` | ACI container group | `ports` (list), `secret_volume` (cert mount), `log_analytics_*` |
| `durable-task-scheduler` | DTS + Task Hub | `task_hub_name`, `ip_allowlist` — uses AzAPI (not yet in azurerm) |
| `function-app-flex-python` | Python Function App | `storage_account_*`, `python_version`, `app_insights_connection_string` |
| `key-vault` | Key Vault | `sku_name`, `soft_delete_retention_days`, `allowed_ip_rules` |
| `private-dns` | Wildcard DNS for ACA | `domain_name`, `dns_record_ip` (ILB IP), `vnet_id` |
| `private-dns-dynamic` | Exact-match DNS for Kafka proxy | `domain_name`, `initial_ip` (container overwrites on boot) |
| `service-bus` | Service Bus + queues | `sku`, `queues` map, `local_auth_enabled` (default: false = Entra ID only) |
| `web-app` | App Service | `docker_image_name`, `allowed_ips`, `log_analytics_workspace_id` |

---

## Environments

### Infrastructure dependency

Both `dev` and `uat` consume outputs from the [Terraform-Landing-Zone](../Terraform-Landing-Zone) infra pipeline via remote state:

```hcl
data "terraform_remote_state" "infra" {
  backend = "azurerm"
  config = {
    resource_group_name  = "tfstate-rg-azu-dev"
    storage_account_name = "tfstatestgaccdev001"
    container_name       = "tfstate"
    key                  = "lzazu-<env>.hub.tfstate"
    use_azuread_auth     = true   # shared key disabled on state storage
  }
}
```

Key outputs consumed: `resource_group`, `saga_resource_group_name`, `subnet_ids[<key>]`, `vnet_id`, `acr_id`, `acr_login_server`, `log_analytics_workspace_ids[<key>]`.

### Feature flags per environment

| Flag | Dev | UAT | Purpose |
|---|---|---|---|
| `enable_web_app` | `false` | `false` | CoreBanking web app |
| `enable_aca` | `false` | `false` | ACA backend services |
| `enable_aci` | `true` | `true` | Kafka proxy (ACI) |
| `enable_saga_demo` | `true` | `false` | SAGA demo (not yet in UAT) |

### Resource naming convention

```
<prefix>-<project>-<purpose>-<env>
```

| Stack | Project code | Example |
|---|---|---|
| Kafka proxy, shared infra | `cb` (CoreBanking) | `aci-cb-kafka-proxy-node1-dev` |
| SAGA demo | `esb` (ESB replacement) | `func-esb-saga-dev`, `sb-esb-saga-dev` |
| Key Vault (shared by both) | `cb` | `kv-cb-dev` |

Storage accounts (no hyphens allowed): `st<project><purpose><env><seq>`, e.g. `stebssagadev001`.

### Tag schema

Every resource receives:
```
environment = "dev" | "uat"
ManagedBy   = "CoreBanking-WebApp"
owner       = "DTI"
project_id  = "Project-CoreBanking"
costcenter  = "Billing-CoreBanking"
```

---

## Security posture

| Concern | Approach |
|---|---|
| **Credentials** | All services use Managed Identity — no SAS tokens, no account keys, no connection strings in code |
| **Secrets** | TLS certs and any third-party API tokens in Key Vault; referenced via `@Microsoft.KeyVault(...)` app settings where possible |
| **Network** | Private endpoints for storage (blob/queue/table), ACA with Internal Load Balancer, ACI in delegated subnet |
| **RBAC** | ABAC-conditioned `Role Based Access Control Administrator` limits the pipeline SP to a defined allowlist of role-definition GUIDs |
| **Audit** | All role assignments are managed by Terraform; infra pipeline SP (`20a5f43a-...`) is the only entity with role-assignment write permissions (within the allowlist) |
| **Storage** | Shared key disabled on all storage accounts — Azure AD auth only |
| **Source control** | `.gitattributes` enforces LF; `local.settings.json` in `.gitignore`; `.funcignore` prevents local settings from deploying |

**Known outstanding:** `CORE_API_TOKEN` is currently in `dev.tfvars` as plaintext. Move to Key Vault (`kv-cb-dev` secret `core-api-token`) and reference via `@Microsoft.KeyVault(...)` before enabling the web app.

---

## Local development

### Prerequisites

- Terraform `>= 1.6.0`
- Azure CLI `>= 2.50.0`
- Azure Functions Core Tools v4 (for SAGA demo only)
- Python 3.11 (for SAGA demo only)
- Docker (for kafka-proxy only)

### Authenticate

```bash
az login
az account set --subscription d3c26c32-6afa-4143-a9f8-2cc41bba8ecc
```

### Run Terraform locally

```bash
cd environments/dev
terraform init -backend-config="backend-dev.conf"
terraform plan -var-file="dev.tfvars"
```

### Run SAGA function locally

```bash
cd app/saga-demo-function
cp local.settings.json.sample local.settings.json
# Edit local.settings.json with your dev resource endpoints

python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
func start
```

Your account needs:
- `Azure Service Bus Data Sender` on `sb-esb-saga-dev`
- `Durable Task Data Contributor` on `dts-esb-saga-dev`

### Build kafka-proxy locally

```bash
cd app/kafka-proxy
docker build -t kafka-proxy .
docker run --rm -p 8443:8443 -p 8082-8085:8082-8085 \
  -e KAFKA_BOOTSTRAP_HOST=bootstrap.oauth.kafka.maudie.staging.saas.tmachine.io \
  -e PROXY_ADVERTISED_HOST=localhost \
  kafka-proxy
```

---

## ADO variable groups

Sensitive pipeline variables are in ADO library groups (not in this repo):

| Group | Environment | Contains |
|---|---|---|
| `CB-WebApp-DEV` | dev | `KAFKA_TOKEN_ENDPOINT`, `KAFKA_CLIENT_ID`, `KAFKA_CLIENT_SECRET`, `KAFKA_OAUTH_SCOPE`, `subscription_id`, `tenant_id`, `AZURE_SUBSCRIPTION` |
| `CB-WebApp-UAT` | uat | Same keys, UAT values |

---

## Contributing

1. Branch from `dev` for development work
2. Test Terraform changes locally with `terraform plan` before pushing
3. The pipeline runs automatically on push to `dev` — it will plan, wait for approval, then apply
4. PR to `uat` promotes to UAT; PR to `main` promotes to production (not yet configured)

**Before committing:**
- No secrets in `.tfvars` files — use ADO library groups or Key Vault references
- Run `terraform fmt -recursive` to ensure consistent formatting
- Ensure `.gitattributes` is not overriding line endings for shell scripts (`*.sh text eol=lf`)

---

## Roadmap

| Item | Status |
|---|---|
| Kafka proxy — dual-node DNS self-registration (HA, zero-downtime restart) | ✅ Done |
| Kafka proxy — inbound public access blocked | ✅ Done |
| SAGA demo — all 6 test scenarios validated in dev | ✅ Done |
| SAGA demo — UAT promotion | Pending team review |
| ESB_Test retirement (saves ~$380/month) | Pending SAGA UAT approval |
| CoreBanking web app — enable with KV-referenced API token | Pending KV migration |
| APIM integration in front of SAGA trigger | Planned |
| Compensation failure alerting (DLQ handler) | Planned |
