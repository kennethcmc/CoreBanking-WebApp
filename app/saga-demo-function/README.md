# SAGA Demo — Durable Functions (Python) + DTS

Demonstrates the **SAGA compensation pattern** using Azure Durable Functions (Python v2) with the **Durable Task Scheduler (DTS)** managed backend.

## What it does

```
Service Bus queue  ──▶  sb_starter  ──▶  saga_orchestrator
                                             │
                              ┌──────────────┼──────────────┐
                              ▼              ▼              ▼
                           task_a  ──▶  task_b  ──▶  task_c
                              │              │              │
                              └──────────────┴──────────────┘
                                On failure, compensate in REVERSE order
```

Each task simulates a step in a distributed transaction:

| Task | What it pretends to do | Compensation |
|---|---|---|
| task_a | Reserve inventory | Release the reservation |
| task_b | Charge credit card | Refund the charge |
| task_c | Send confirmation | Send cancellation |

## Success flow

Send a message like:
```json
{"transaction_id": "txn-001"}
```

Orchestrator runs A → B → C, returns:
```json
{
  "status": "success",
  "transaction_id": "txn-001",
  "results": { "task_a": {...}, "task_b": {...}, "task_c": {...} }
}
```

## Failure / compensation flow

Send a message like:
```json
{"transaction_id": "txn-002", "fail_at": "task_b"}
```

Orchestrator runs A (success), then B raises → compensates A only (C never ran). Returns:
```json
{
  "status": "compensated",
  "transaction_id": "txn-002",
  "error": "Simulated failure in task_b",
  "completed_before_failure": ["task_a"],
  "compensations": [
    {"task": "task_a", "outcome": "compensated", "detail": {...}}
  ]
}
```

---

## How to deploy

### Option 1: Azure DevOps pipeline (automatic)

Commit/push to `dev` branch. The pipeline will:
1. Build the function zip (if code changed)
2. Terraform plan + apply
3. Deploy the zip to the Function App

### Option 2: Manual deploy from your laptop

Prerequisites: `az` CLI + Azure Functions Core Tools v4 installed.

```bash
cd app/saga-demo-function

# Authenticate
az login
az account set --subscription <your-sub-id>

# Deploy
func azure functionapp publish func-cb-saga-dev --python
```

---

## How to test

### 1. Send a message to the Service Bus queue

Send a message (authenticates via Azure AD using your `az login` session — your
account needs the `Azure Service Bus Data Sender` role, or `Data Owner`, on the
`sb-cb-saga-dev` namespace):

```bash
# Send a SUCCESS message
az servicebus queue send \
  --namespace-name sb-cb-saga-dev \
  --queue-name saga-trigger-queue \
  --body '{"transaction_id": "txn-001"}'

# Send a FAILURE message (triggers compensation)
az servicebus queue send \
  --namespace-name sb-cb-saga-dev \
  --queue-name saga-trigger-queue \
  --body '{"transaction_id": "txn-002", "fail_at": "task_b"}'
```

*Note:* `az servicebus queue send` requires the `service-bus` CLI extension:
```bash
az extension add --name service-bus
```

### 2. Watch the Task Hub Dashboard

1. Open Azure Portal → Resource group `rg-cb-saga-dev` → `dts-cb-saga-dev`
2. Click **Task Hub** in the left blade
3. Click **Dashboard** — you'll see the orchestration instances, status, history, and duration
4. Click an instance to see the step-by-step execution timeline (great for observability!)

### 3. View logs in Application Insights

Portal → `appi-cb-saga-dev` → Logs → run:
```kql
traces
| where timestamp > ago(10m)
| where cloud_RoleName == "func-cb-saga-dev"
| order by timestamp desc
```

Filter by `transaction_id` to trace a specific SAGA end-to-end.

---

## Local development

1. Copy the sample settings:
   ```bash
   cp local.settings.json.sample local.settings.json
   ```
2. Update `ServiceBusConnection__fullyQualifiedNamespace` and `DURABLE_TASK_SCHEDULER_CONNECTION_STRING` to point to dev.
3. Log into Azure so your identity is picked up by `DefaultAzureCredential`:
   ```bash
   az login
   ```
4. Install deps + run:
   ```bash
   python -m venv .venv
   source .venv/bin/activate   # Windows: .venv\Scripts\activate
   pip install -r requirements.txt
   func start
   ```

Your local machine needs:
- **Service Bus** roles: `Azure Service Bus Data Receiver` AND `Azure Service Bus Data Sender` on `sb-cb-saga-dev`
- **DTS** role: `Durable Task Data Contributor` on `dts-cb-saga-dev`

Ask the platform team if you need these granted.

