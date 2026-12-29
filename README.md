# Azure Container Apps API and Queue Worker

A containerized HTTP API and a background worker on Azure Container Apps, connected by a Storage Queue and scaled with KEDA. Infrastructure is defined in Terraform, and the full job flow also runs locally with Docker Compose.

![Dashboard with submitted jobs](docs/screenshots/dashboard-jobs-submitted.png)

## Overview

The API accepts jobs and puts them on a queue. The worker picks them up, processes them and deletes them. The project covers the platform work around that flow:

- one public service and one internal service in a shared environment;
- one managed identity per app, used for image pulls and Key Vault access;
- event-driven autoscaling: HTTP concurrency for the API, queue length for the worker;
- custom domain and Azure-managed certificate.

Job processing is simulated: each task type waits for a short random time. Real work belongs in `processJob()` in `apps/worker/src/index.ts`.

## Key features

- **Asynchronous path**: `POST /jobs` → Storage Queue → worker
- **Synchronous path**: `GET /worker/status` on the API calls the worker over internal DNS
- **KEDA autoscaling**, scale-to-zero capable
- **Secrets from Key Vault**: the storage connection string is a Key Vault reference, never part of an image
- **Private registry** with the admin account disabled
- **Dashboard** at `/` with live status and a job form, no frontend build step
- **Graceful shutdown**: on SIGTERM the worker finishes the current batch and exits
- **Multi-stage, non-root images**

## Technology stack

| Area | Technology |
|---|---|
| Applications | Node.js 24, TypeScript, Express 4, Azure SDK for JavaScript |
| Platform | Azure Container Apps (Consumption), KEDA, Storage Queue |
| Security | Key Vault, user-assigned managed identities, Azure RBAC |
| Infrastructure as code | Terraform >= 1.6, `azurerm` ~> 4.0, `random` >= 3.6, `Azure/naming/azurerm` ~> 0.4 |
| Observability | Log Analytics |
| Local development | Docker Compose, Azurite |

## Architecture

```mermaid
flowchart LR
  C[Client] -- "HTTPS, custom domain" --> API
  subgraph ENV["Container Apps environment"]
    API["API<br/>public ingress"] -- "GET /status" --> W["Worker<br/>internal ingress"]
  end
  API -- enqueue --> Q[("Storage Queue: jobs")]
  Q -- "poll, delete" --> W
  Q -. "queue length (KEDA)" .-> W
  KV["Key Vault"] -. secrets .-> ENV
  ACR["Container Registry"] -. images .-> ENV
  ENV -. logs .-> LA["Log Analytics"]
```

### Project structure

```
.
├── apps/
│   ├── api/                 # Express API and static dashboard
│   └── worker/              # Queue consumer with internal status endpoints
├── terraform/               # One file per concern, plus *.example files
├── scripts/
│   ├── deploy.sh            # First deployment: registry, images, platform
│   └── build-and-push.sh    # Builds linux/amd64 images and pushes them
├── docs/screenshots/
├── docker-compose.yml       # Local stack with the Azurite queue emulator
└── .env.example
```

## Prerequisites

**Local run:** Docker with Compose v2.

**Azure deployment:** Azure CLI, Terraform >= 1.6, Docker, permission to create resources and role assignments, an existing storage account and container for Terraform state, and a domain whose nameservers you can change.

## Run locally

No Azure account is needed:

```bash
docker compose up --build
```

Open <http://localhost:3000>. If the port is taken, use `API_PORT=8080 docker compose up --build`. Key Vault shows as "not configured", which is expected locally.

To work on one app without Docker:

```bash
cd apps/api      # or apps/worker
npm ci
npm run build
npm run dev
```

This needs the variables from `.env.example` in the shell.

## Installation on Azure

### 1. Configure

```bash
az login
cd terraform
cp terraform.tfvars.example terraform.tfvars
cp backend.hcl.example backend.hcl
```

Edit both files. They are git-ignored.

### 2. Deploy

```bash
cd ..
./scripts/deploy.sh
```

The script creates the registry, pushes both images, then creates everything else. Terraform asks for confirmation before each apply.

### 3. Custom domain

Azure issues a managed certificate only after the hostname is registered on the app, so this takes several steps:

```bash
cd terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
RG=$(terraform output -raw resource_group_name)
APP=$(terraform output -raw api_app_name)
CAE=$(terraform output -raw container_apps_environment_name)
DOMAIN=api.example.com

# 1. Set these nameservers at the registrar and wait for propagation.
terraform output dns_zone_name_servers

# 2. Register the hostname.
az containerapp hostname add --hostname "$DOMAIN" -g "$RG" -n "$APP"

# 3. Set enable_managed_certificate = true in terraform.tfvars, then:
terraform apply

# 4. Bind the certificate.
az containerapp hostname bind --hostname "$DOMAIN" -g "$RG" -n "$APP" \
  --environment "$CAE" --validation-method CNAME
```

The binding uses the CLI because `azurerm_container_app_custom_domain` did not accept managed certificate IDs when this was built ([provider issue 25788](https://github.com/hashicorp/terraform-provider-azurerm/issues/25788)).

### Release a new version

Use a new tag, so that Container Apps creates a new revision:

```bash
./scripts/build-and-push.sh v1.1.0
# set api_image = "api:v1.1.0" and worker_image = "worker:v1.1.0" in terraform.tfvars
terraform -chdir=terraform apply
```

## Configuration

### Application environment variables

| Variable | App | Default | Description |
|---|---|---|---|
| `AZURE_STORAGE_CONNECTION_STRING` | both | none | Required by the worker. Without it the API starts, but `POST /jobs` returns 503 |
| `AZURE_STORAGE_QUEUE_NAME` | both | `jobs` | Queue name, created if missing |
| `AZURE_KEY_VAULT_URL` | both | none | Enables the Key Vault client |
| `AZURE_CLIENT_ID` | both | none | Managed identity used by `DefaultAzureCredential` |
| `ENVIRONMENT` | both | `unknown` | Label shown in responses and logs |
| `PORT` | both | `3000` API, `3001` worker | Listen port |
| `WORKER_URL` | API | none | Internal worker address |
| `POLL_INTERVAL_MS` | worker | `5000` | Wait between polls when the queue is empty |

### Terraform variables

| Variable | Example | Description |
|---|---|---|
| `environment`, `owner` | `dev`, `example-team` | Used in resource names and tags |
| `location`, `resource_group_name` | `northeurope`, `rg-dev-container-apps` | Placement |
| `custom_domain_name`, `dns_zone_name` | `api.example.com`, `example.com` | API hostname and its zone |
| `dns_zone_resource_group_name` | `rg-dev-dns` | Separate resource group for the zone |
| `enable_managed_certificate` | `false` | Set to `true` after the hostname is registered |
| `api_image`, `worker_image` | `api:latest`, `worker:latest` | Repository and tag in ACR |
| `api_cpu`, `api_memory`, `worker_cpu`, `worker_memory` | `0.25`, `0.5Gi` | Container size |
| `api_min_replicas`, `api_max_replicas` | `1`, `10` | API scaling range |
| `worker_min_replicas`, `worker_max_replicas` | `1`, `20` | Worker scaling range |
| `queue_length_threshold` | `10` | Queue messages per worker replica |
| `tags` | map | Extra tags |

The API scales at 100 concurrent requests per replica. Set a minimum of `0` for scale-to-zero.

## Usage examples

| Endpoint | Description |
|---|---|
| `GET /` | Dashboard |
| `GET /health` | Liveness and dependency configuration |
| `GET /api/info` | Service metadata |
| `POST /jobs` | Enqueue `{"task": string, "payload": object}` |
| `GET /worker/status` | Worker status through the internal network |

```bash
curl -s -X POST http://localhost:3000/jobs \
  -H 'Content-Type: application/json' \
  -d '{"task":"process-data","payload":{"id":123}}'
```

```json
{"jobId":"d7084b61-80ee-4de6-b14c-51e3487348f7","status":"queued","messageId":"36411461-002d-43c0-915e-a3b457ebf792","task":"process-data","createdAt":"2026-12-29T14:19:26.175Z"}
```

`docker compose logs worker`:

```
[INFO] Processing job: id=d7084b61-80ee-4de6-b14c-51e3487348f7, task=process-data, source=api
[INFO] Job completed: id=d7084b61-80ee-4de6-b14c-51e3487348f7, task=process-data, duration=1022ms
```

On Azure, query completed jobs in Log Analytics:

```kusto
ContainerAppConsoleLogs_CL
| where Log_s contains "Job completed"
| order by TimeGenerated desc
```

## Cleanup

The DNS zone and its resource group have `prevent_destroy`, so `terraform destroy` is refused by default. To remove everything, delete both `lifecycle` blocks in `dns.tf` and point the domain's nameservers elsewhere first.

## Validation status

- Both apps compile with TypeScript in strict mode, and `npm audit` reports no known vulnerabilities (December 2026).
- The Compose stack was tested end to end: four jobs submitted and processed, dashboard checked in a browser, worker stopped cleanly on SIGTERM.
- `terraform fmt` and `terraform validate` pass, with one deprecation warning (`enable_rbac_authorization`).
- The deploy scripts were run with stubbed cloud CLIs to check their order and arguments, not against a live subscription.
- An earlier revision was deployed to Azure in August 2026, when the screenshots were taken. It is no longer online, and the current revision has not been re-applied.
- The repository has no automated tests yet.

## Known limitations

- **Terraform state contains secrets**, including the storage connection string. Restrict access to the state backend.
- `POST /jobs` has no authentication or rate limiting.
- A job that keeps failing returns to the queue until its message expires. There is no dead-letter queue.
- `/health` reports whether clients are configured; it does not probe the dependencies.
- Key Vault, the registry and the storage account have public endpoints, and purge protection is off.

## Roadmap

- Identity-based queue access instead of a connection string
- Dead-letter handling for failing jobs
- API authentication
- Unit and integration tests, and a CI pipeline
- Move the DNS zone to its own Terraform stack
