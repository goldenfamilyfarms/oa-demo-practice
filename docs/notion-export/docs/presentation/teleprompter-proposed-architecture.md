# Teleprompter Script — Proposed Architecture

> This script walks through the architecture diagram. Point at the diagram as you speak. Keep it visual.

---

## OPENING — THE BIG PICTURE

[SLIDE: proposed architecture diagram]

Here's how it all fits together.

The architecture has four layers. Ensemble's existing infrastructure at the top. A single collection layer in the middle. Grafana Cloud backends for storage and query. And the visualization, alerting, and reliability layer that consumes it all.

Let me walk through each layer.

---

## LAYER 1 — ENSEMBLE'S INFRASTRUCTURE

[POINT: AKS primary cluster on diagram]

At the top, Ensemble's existing infrastructure. This doesn't change.

AKS primary runs the full service stack. Web frontend on port eighty-eighty. API gateway on eighty-eighty-one. Product catalog, cart and checkout, payment service, and PostgreSQL.

[POINT: AWS secondary]

AWS secondary runs replicas of the frontend and API gateway for geographic distribution and failover.

[POINT: edge layer]

CDN and load balancer at the edge, handling static assets and traffic distribution.

The infrastructure stays the same. What changes is how we observe it.

---

## LAYER 2 — GRAFANA ALLOY (COLLECTION)

[POINT: Alloy nodes on diagram]

This is the collection layer. Grafana Alloy deploys as a DaemonSet on both clusters.

It replaces three agents with one. Telegraf, Splunk Forwarder, and New Relic Agent — all gone. One binary handles all three signal types.

[POINT: dotted lines from services to Alloy]

Every service sends three signals to Alloy. Prometheus metrics via a /metrics endpoint. Structured JSON logs to stdout. And OTLP traces via gRPC.

Alloy auto-discovers pods using Kubernetes service discovery. Any pod with the scrape annotation gets picked up automatically. New services get monitoring within seconds of deployment — no manual config changes.

The key detail — and this is what makes everything downstream work — Alloy injects consistent labels on all telemetry at the point of collection. Cluster, namespace, service, environment. Same labels on metrics, logs, and traces. That's what enables cross-signal correlation later.

[POINT: identical Alloy on AWS]

Identical configuration on both clusters. Same config file, same labels. Zero coverage drift between AKS and AWS. That solves the multi-cloud visibility gap we identified.

---

## LAYER 3 — GRAFANA CLOUD BACKENDS

[POINT: Mimir, Loki, Tempo on diagram]

Alloy ships all three signals to Grafana Cloud.

Metrics go to Mimir via Prometheus remote write. Logs go to Loki via the Loki push API. Traces go to Tempo via OTLP gRPC on port forty-three seventeen.

Three backends, but they're not silos. This is the critical difference from the current stack.

[PAUSE — emphasize this]

Mimir metrics contain exemplars — individual trace IDs embedded in metric data points. Click an exemplar on a latency graph, and you jump directly to the trace in Tempo.

Loki log lines contain trace ID fields. Click a trace ID in a log line, and you open the trace in Tempo.

Tempo spans link back to Loki logs. Click the logs icon on a span, and you see every log line for that specific trace.

Metric to trace. Log to trace. Trace to log. Full round-trip correlation. One click at every pivot point.

With InfluxDB, Splunk, and New Relic — none of these links exist. That's the thirty to sixty minute MTTR penalty we identified. This eliminates it.

---

## LAYER 4 — VISUALIZATION AND RELIABILITY

[POINT: dashboards on diagram]

Six dashboards provisioned via Terraform. Executive overview for platform-wide health. Service RED metrics for per-service drill-down. Infrastructure for Kubernetes visibility. Black Friday simulation for peak event monitoring. Log exploration and distributed tracing for investigation.

All dashboards, all data sources, one UI. No more three separate dashboard platforms.

[POINT: alerting and SLO on diagram]

Grafana Alerting with five unified rules — error rate, latency, CPU, memory, and SLO burn rate. Every rule has a dashboard deep-link. One click from the alert to the investigation context.

Grafana Cloud SLO with the checkout service at ninety-nine point nine percent availability. Multi-window burn-rate alerting on five-minute and one-hour windows. The early warning system that didn't exist during Black Friday.

[POINT: OnCall, Slack, PagerDuty]

OnCall handles escalation. Critical alerts go to PagerDuty and Slack. Warning alerts go to Slack. Every alert reaches at least two channels. One escalation path instead of three fragmented systems.

---

## THE REPLACED TOOLS

[POINT: decommissioned tools at bottom of diagram]

And at the bottom — the three tools being replaced.

InfluxDB plus Telegraf — replaced by Mimir plus Alloy.
Splunk — replaced by Loki plus Alloy.
New Relic — replaced by Tempo plus OTel SDK plus Alloy.

Three vendors, three contracts, three skill sets — consolidated into one platform, one contract, one skill set.

---

## CONFIGURATION AS CODE

One more thing before I go to the live demo.

Everything you're about to see is provisioned from code. Dashboards, alert rules, SLOs, notification channels — all defined in Terraform and version-controlled.

The entire environment rebuilds from a single make command. Dashboards are JSON files in the repo. Alloy config is a single file. Infrastructure is Terraform modules for AKS and AWS. Services deploy via a Helm chart.

This isn't a manual setup. It's reproducible, auditable, and diffable. That matters for a team managing observability across two clouds.

---

## TRANSITION TO LIVE DEMO

[PAUSE — shift energy up]

That's the architecture on paper. Now let me show you what it actually looks like with real telemetry flowing.

I've built a mock version of Ensemble's platform — five Go microservices matching this architecture. Each one is instrumented with OpenTelemetry, exposes Prometheus metrics, and writes structured JSON logs with embedded trace IDs.

Everything runs locally via Docker Compose with Alloy as the single collector, shipping to a Grafana Cloud stack. I also have k6 load test scripts for normal traffic, a Black Friday surge, and a degraded scenario where the payment service starts failing.

Rather than just showing slides, I wanted to demonstrate what the consolidated stack actually looks like under pressure.

Let me switch to Grafana.

[SWITCH TO GRAFANA CLOUD — BEGIN LIVE DEMO]
