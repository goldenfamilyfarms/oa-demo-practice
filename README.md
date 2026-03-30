# Ensemble Observability Demo

End-to-end Grafana Cloud observability demo for a 90-minute Observability Architect interview. Simulates "Ensemble" — a large clothing retailer that suffered a Black Friday outage due to fragmented monitoring.

## What's Inside

| Directory | Purpose |
|---|---|
| `docs/discovery/` | Current architecture, discovery questions, gap analysis |
| `docs/presentation/` | Demo script, migration roadmap, cost comparison, runbooks |
| `infra/` | Terraform modules, Helm charts, K8s manifests |
| `services/` | Go microservices (frontend, API gateway, catalog, cart, payment) |
| `grafana/` | Alloy config, Grafana Cloud Terraform, dashboard JSON |
| `load-tests/` | k6 scripts for normal, peak, and degraded scenarios |
| `scripts/` | Setup, teardown, and validation scripts |

## Prerequisites

Install the following before running:

| Tool | Min Version | Purpose |
|---|---|---|
| [Terraform](https://developer.hashicorp.com/terraform/install) | 1.5+ | Infrastructure provisioning (AKS, AWS, Grafana Cloud) |
| [Helm](https://helm.sh/docs/intro/install/) | 3.12+ | Kubernetes service deployment |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | 1.27+ | Cluster management |
| [k6](https://k6.io/docs/get-started/installation/) | 0.47+ | Load testing |
| [Docker](https://docs.docker.com/get-docker/) | 24+ | Container builds |
| [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli) | 2.50+ | AKS authentication |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | 2.x | AWS resource access |

### Cloud Credentials

You need active credentials for:

- **Azure** — subscription with permissions to create AKS clusters
- **AWS** — IAM credentials with EKS/EC2 permissions
- **Grafana Cloud** — API key with Admin role on your stack

## Quick Start

```bash
# 1. Copy and fill in environment variables
cp .env.example .env
# Edit .env with your credentials

# 2. Provision everything
make all

# 3. Validate the deployment
make validate

# 4. Run load tests
make load-normal    # steady-state ~50 RPS
make load-peak      # Black Friday surge ~500 RPS
make load-degraded  # error + latency injection
```

## Teardown

```bash
# Remove all cloud resources to avoid ongoing costs
make destroy
```

## Environment Variables

All secrets are managed via environment variables — nothing is hardcoded. See [`.env.example`](.env.example) for the full list:

| Variable | Description |
|---|---|
| `GRAFANA_CLOUD_API_KEY` | Grafana Cloud API key (Admin role) |
| `GRAFANA_CLOUD_STACK_SLUG` | Your Grafana Cloud stack slug |
| `GRAFANA_CLOUD_ORG_ID` | Grafana Cloud organization ID |
| `AKS_RESOURCE_GROUP` | Azure resource group for AKS cluster |
| `AKS_CLUSTER_NAME` | AKS cluster name |
| `AWS_REGION` | AWS region for secondary resources |
| `SLACK_WEBHOOK_URL` | Slack incoming webhook for alert notifications |
| `PAGERDUTY_INTEGRATION_KEY` | PagerDuty integration key for escalations |

## Project Structure

```
ensemble-observability-demo/
├── Makefile              # Single entry point: make all / make destroy
├── README.md
├── .env.example          # Template for required env vars
├── docs/
│   ├── discovery/        # Phase 1: architecture, questions, gap analysis
│   └── presentation/     # Phase 3: demo script, roadmap, runbooks
├── infra/
│   ├── terraform/        # AKS + AWS provisioning
│   ├── helm/             # Service deployment charts
│   └── k8s/              # Namespace and network policy manifests
├── services/             # Go microservices with OTel instrumentation
├── grafana/
│   ├── alloy/            # Telemetry collector config
│   ├── terraform/        # Grafana Cloud provisioning
│   └── dashboards/       # Dashboard JSON definitions
├── load-tests/           # k6 scenario scripts
└── scripts/              # setup.sh, teardown.sh, validate.sh
```

## License

Private — interview preparation material.
