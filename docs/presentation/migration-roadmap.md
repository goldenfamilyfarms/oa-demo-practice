# Ensemble — Migration Roadmap: Current Tooling to Grafana Cloud

> **Document Purpose**: Phased adoption plan for migrating Ensemble from the current fragmented monitoring stack (InfluxDB, Splunk, New Relic) to a unified Grafana Cloud observability platform. Each phase follows a parallel-run → validate → decommission pattern to minimize risk.

---

## Migration Principles

1. **No big bang** — every migration phase runs the new system in parallel with the existing tool before cutover
2. **Validate before decommission** — each phase has explicit success criteria that must be met before the legacy tool is removed
3. **Incremental value** — each phase delivers measurable improvements independently; later phases are not blocked by earlier ones
4. **Rollback-safe** — legacy tools remain operational until validation is complete; rollback is always possible

---

## Phase Overview

| Phase | Duration | Focus | Tools Affected | Risk Level |
|---|---|---|---|---|
| **Phase 0** | Week 1–2 | Foundation — deploy Alloy, provision Grafana Cloud stack | New (Alloy, Grafana Cloud) | Low |
| **Phase 1** | Week 3–6 | Metrics migration — InfluxDB → Mimir | InfluxDB, Telegraf → Mimir, Alloy | Medium |
| **Phase 2** | Week 7–10 | Logs migration — Splunk → Loki | Splunk → Loki, Alloy | Medium-High |
| **Phase 3** | Week 11–14 | Traces migration — New Relic → Tempo | New Relic → Tempo, OTel SDK | Medium |
| **Phase 4** | Week 15–17 | Alerting and SLO — unified alerting + new SLO capability | Kapacitor, Splunk Alerts, NR Alerts → Grafana Alerting, OnCall, SLO | Medium |
| **Phase 5** | Week 18–20 | Decommission legacy tools and finalize | InfluxDB, Splunk, New Relic | Low |

**Total estimated timeline**: 20 weeks (5 months)

---

## Phase 0: Foundation (Weeks 1–2)

### Objective
Deploy the Grafana Cloud infrastructure and Alloy collectors without disrupting existing monitoring.

### Activities

| Activity | Detail |
|---|---|
| Provision Grafana Cloud stack | Create Grafana Cloud organization, configure Mimir/Loki/Tempo endpoints, generate API keys |
| Deploy Alloy DaemonSet on AKS primary | Install Alloy with Prometheus scrape, log collection, and OTLP receiver — all forwarding to Grafana Cloud |
| Deploy Alloy DaemonSet on AWS secondary | Identical configuration to AKS primary — consistent labels from day one |
| Configure Terraform Grafana provider | Set up `grafana/terraform/` with provider config, dashboard folder, notification channels |
| Provision initial dashboards | Deploy Executive Overview and Infrastructure dashboards to validate data flow |
| Team onboarding | Introduce Grafana Cloud UI, PromQL basics, and Explore workflow to the on-call team |

### Success Criteria

- [ ] Alloy running on both clusters, collecting metrics from all annotated pods
- [ ] Metrics visible in Grafana Cloud Mimir (verify via Explore → `grafanacloud-prom`)
- [ ] Logs visible in Grafana Cloud Loki (verify via Explore → `grafanacloud-logs`)
- [ ] At least one dashboard rendering live data
- [ ] No impact on existing InfluxDB, Splunk, or New Relic data collection

### Risk Mitigation

| Risk | Mitigation |
|---|---|
| Alloy misconfiguration drops telemetry | Deploy Alloy alongside existing agents — legacy agents continue collecting independently |
| Grafana Cloud API key exposure | Store keys in environment variables; rotate immediately if compromised |
| Network policy blocks Alloy egress | Pre-validate egress rules for Grafana Cloud endpoints before deployment |

---

## Phase 1: Metrics Migration — InfluxDB → Mimir (Weeks 3–6)

### Objective
Achieve metric parity between InfluxDB and Mimir, then redirect metric consumers to Grafana Cloud.

### Activities

| Week | Activity |
|---|---|
| 3 | Audit InfluxDB dashboards and alerts — catalog every metric, query, and threshold in use |
| 3–4 | Ensure all services expose Prometheus `/metrics` endpoints via OTel SDK; verify Alloy scrape targets match InfluxDB/Telegraf coverage |
| 4–5 | Rebuild InfluxDB dashboards in Grafana using Mimir as the data source; deploy Service RED Metrics and Infrastructure dashboards |
| 5 | Run parallel comparison: same time window, same metrics, InfluxDB vs Mimir — validate numeric parity |
| 6 | Migrate Kapacitor alert rules to Grafana Alerting (PromQL equivalents); validate alert firing behavior |
| 6 | Redirect on-call team to Grafana dashboards for infrastructure metrics; InfluxDB becomes read-only backup |

### Success Criteria

- [ ] All infrastructure metrics available in Mimir with < 5% deviation from InfluxDB values
- [ ] All InfluxDB dashboards have Grafana equivalents rendering from Mimir
- [ ] Kapacitor alert rules migrated to Grafana Alerting and firing correctly
- [ ] On-call team using Grafana as primary metrics UI for at least 1 week without reverting
- [ ] Kubernetes platform metrics (HPA, pod lifecycle) visible in Mimir — net new coverage

### Risk Mitigation

| Risk | Mitigation |
|---|---|
| Metric naming differences (InfluxQL vs PromQL) | Build a metric mapping table during audit; validate each metric individually |
| Missing metrics in Mimir | Keep Telegraf agents running in parallel until parity is confirmed; do not remove Telegraf until Phase 5 |
| Alert rule translation errors | Run both Kapacitor and Grafana Alerting in parallel for 1 week; compare alert firing events |
| Team resistance to new UI | Pair on-call engineers with Grafana during incidents for the first week; provide PromQL cheat sheet |

---

## Phase 2: Logs Migration — Splunk → Loki (Weeks 7–10)

### Objective
Achieve log parity between Splunk and Loki, with the added benefit of trace correlation.

### Activities

| Week | Activity |
|---|---|
| 7 | Audit Splunk saved searches, dashboards, and alerts — catalog every SPL query in active use |
| 7–8 | Ensure all services emit structured JSON logs to stdout with `traceID`, `service`, `level` fields; verify Alloy log collection pipeline |
| 8–9 | Dual-ship logs: Alloy sends to Loki while Splunk Forwarder continues sending to Splunk — both receive identical log streams |
| 9 | Rebuild Splunk saved searches as LogQL queries in Grafana; deploy Log Exploration dashboard |
| 9–10 | Validate log-to-trace correlation: click a log line in Loki → verify trace opens in Tempo |
| 10 | Migrate Splunk log-based alerts to Grafana Alerting (LogQL); redirect on-call team to Grafana for log investigation |

### Success Criteria

- [ ] All application logs flowing to Loki with structured fields (`traceID`, `service`, `level`)
- [ ] Splunk saved searches have LogQL equivalents returning matching results
- [ ] Log-to-trace correlation working: clicking a trace ID in Loki opens the trace in Tempo
- [ ] No log ingestion lag during a simulated peak load test (run `k6 run load-tests/peak.js`)
- [ ] On-call team using Grafana Explore for log investigation for at least 1 week
- [ ] Splunk log-based alerts migrated to Grafana Alerting

### Risk Mitigation

| Risk | Mitigation |
|---|---|
| Splunk ingestion cost during dual-ship | Dual-ship period is limited to 2–3 weeks; Splunk volume does not increase (same logs, same forwarder) |
| LogQL learning curve for SPL-proficient engineers | Provide SPL-to-LogQL translation guide; pair engineers during first week of Loki usage |
| Missing log fields in structured output | Audit log schemas before migration; add missing fields (especially `traceID`) to service logging config |
| Compliance/retention requirements tied to Splunk | Verify Loki retention policies meet compliance needs before decommissioning Splunk; extend dual-ship if needed |

---

## Phase 3: Traces Migration — New Relic → Tempo (Weeks 11–14)

### Objective
Replace New Relic APM with OpenTelemetry instrumentation and Grafana Cloud Tempo.

### Activities

| Week | Activity |
|---|---|
| 11 | Audit New Relic instrumentation — catalog instrumented services, custom spans, transaction naming, alert rules |
| 11–12 | Instrument all services with OTel SDK (Go `otel-init` shared module); configure OTLP export to Alloy |
| 12–13 | Run parallel: OTel traces → Tempo alongside New Relic agents → New Relic. Compare service maps, trace counts, error detection |
| 13 | Deploy Distributed Tracing dashboard; validate service map completeness, span waterfall accuracy |
| 13–14 | Validate trace-to-log and trace-to-metric correlation: exemplars in Mimir link to Tempo traces; Tempo spans link to Loki logs |
| 14 | Remove New Relic agents from services; Tempo becomes the sole trace backend |

### Success Criteria

- [ ] All services instrumented with OTel SDK and exporting traces via OTLP
- [ ] Tempo service map shows all 6 service tiers plus external payment gateway dependency
- [ ] Trace-to-log correlation working: clicking logs icon on a Tempo span shows Loki log lines
- [ ] Metric exemplars in Mimir link to Tempo trace IDs
- [ ] Trace coverage at parity with or exceeding New Relic (all services, including those NR may have missed)
- [ ] New Relic agents removed from all service deployments

### Risk Mitigation

| Risk | Mitigation |
|---|---|
| OTel SDK introduces performance overhead | Benchmark service latency before and after OTel instrumentation; tune sampling rate if needed |
| Missing custom spans from New Relic | Audit NR custom instrumentation during week 11; replicate critical custom spans in OTel SDK |
| Incomplete trace propagation across service boundaries | Validate end-to-end trace propagation (frontend → payment) during parallel run; fix context propagation gaps before cutover |
| New Relic contract/licensing implications | Coordinate with procurement; New Relic removal may require contract wind-down period |

---

## Phase 4: Unified Alerting and SLO (Weeks 15–17)

### Objective
Consolidate all alerting under Grafana Alerting + OnCall and introduce SLO capability.

### Activities

| Week | Activity |
|---|---|
| 15 | Audit remaining legacy alerts across all three tools; identify any not yet migrated in Phases 1–3 |
| 15 | Configure Grafana OnCall with Slack webhook and PagerDuty integration; define escalation policies |
| 15–16 | Define checkout service SLO: 99.9% availability, multi-window burn-rate alerting (5m, 1h, 30d) |
| 16 | Configure notification routing: all alerts → Slack; critical severity → PagerDuty (continue=true) |
| 16–17 | Run a simulated incident (degraded load test) end-to-end: alert fires → OnCall routes → Slack + PagerDuty → engineer investigates via dashboard deep-link |
| 17 | Disable legacy alerting in Kapacitor, Splunk, and New Relic; Grafana Alerting becomes the sole alert source |

### Success Criteria

- [ ] All alert rules consolidated in Grafana Alerting (5 rules minimum: error rate, latency, CPU, memory, SLO burn)
- [ ] Every alert rule has ≥ 2 notification channels and a dashboard deep-link annotation
- [ ] OnCall escalation policy tested end-to-end with simulated incident
- [ ] Checkout SLO active with error budget tracking and burn-rate alerting on 5m and 1h windows
- [ ] Legacy alerting disabled in all three tools
- [ ] On-call team confirms single escalation path is operational

### Risk Mitigation

| Risk | Mitigation |
|---|---|
| Alert gap during transition | Run Grafana Alerting in parallel with legacy alerts for 1 week before disabling legacy |
| SLO target too aggressive or too lenient | Start with 99.9% based on historical error rates; adjust after 30-day observation window |
| Notification channel misconfiguration | Test Slack and PagerDuty delivery with a test alert before going live; verify routing rules |
| Alert fatigue from duplicates during parallel run | Label Grafana alerts with `source=grafana-migration` during parallel period; filter in Slack channel |

---

## Phase 5: Decommission Legacy Tools (Weeks 18–20)

### Objective
Remove InfluxDB, Splunk, and New Relic from the environment. Confirm Grafana Cloud is the sole observability platform.

### Activities

| Week | Activity |
|---|---|
| 18 | Final validation: run all three load scenarios (normal, peak, degraded) with only Grafana Cloud monitoring active |
| 18 | Verify all 6 dashboards render correctly, all alerts fire as expected, SLO tracks accurately |
| 18–19 | Remove Telegraf agents from all nodes |
| 19 | Remove Splunk Universal Forwarders from all nodes; archive Splunk data per retention policy |
| 19 | Confirm New Relic agents already removed in Phase 3; cancel or downgrade New Relic subscription |
| 19–20 | Remove InfluxDB infrastructure (database, Kapacitor); archive historical data if needed |
| 20 | Final documentation: update runbooks, on-call guides, and architecture diagrams to reflect Grafana Cloud as the sole platform |

### Success Criteria

- [ ] All three load scenarios (normal, peak, degraded) pass with Grafana Cloud as the sole monitoring platform
- [ ] No legacy agents (Telegraf, Splunk Forwarder, New Relic Agent) running on any node
- [ ] No legacy alerting systems active
- [ ] Historical data archived per compliance requirements
- [ ] Runbooks and on-call documentation updated
- [ ] Team confirms no dependency on legacy tools for daily operations

### Risk Mitigation

| Risk | Mitigation |
|---|---|
| Undiscovered dependency on legacy tool | Run a 1-week "dark period" where legacy tools are stopped but not deleted; monitor for any team member attempting to access them |
| Compliance requirement for historical Splunk data | Archive Splunk indexes to cold storage before decommission; verify retention period with compliance team |
| Cost overlap during transition | Budget for 2–3 months of dual licensing (legacy + Grafana Cloud); decommission reduces cost after Phase 5 |

---

## Timeline Summary

```
Week  1  2  3  4  5  6  7  8  9  10  11  12  13  14  15  16  17  18  19  20
      ├──────┤
      Phase 0: Foundation (Alloy + Grafana Cloud stack)
               ├────────────────┤
               Phase 1: Metrics (InfluxDB → Mimir)
                                    ├────────────────┤
                                    Phase 2: Logs (Splunk → Loki)
                                                         ├────────────────┤
                                                         Phase 3: Traces (NR → Tempo)
                                                                              ├───────────┤
                                                                              Phase 4: Alerting + SLO
                                                                                             ├──────────┤
                                                                                             Phase 5: Decommission
```

---

## Migration Risk Summary

| Risk Category | Highest Risk Phase | Mitigation Strategy |
|---|---|---|
| **Data loss** | Phase 2 (logs) | Dual-ship logs to both Splunk and Loki; validate parity before cutover |
| **Alert gap** | Phase 4 (alerting) | Parallel-run legacy and Grafana alerts for 1 week before disabling legacy |
| **Team adoption** | Phase 1 (first UI change) | Pair on-call engineers with Grafana during incidents; provide query language cheat sheets |
| **Performance impact** | Phase 3 (OTel SDK) | Benchmark before/after instrumentation; tune sampling if overhead exceeds 2% |
| **Contract/licensing** | Phase 5 (decommission) | Coordinate with procurement early; align decommission with contract renewal dates |
| **Compliance** | Phase 2 & 5 (Splunk data) | Verify retention requirements; archive before decommission |

---

## Post-Migration Steady State

After Phase 5, Ensemble's observability stack consists of:

| Component | Role |
|---|---|
| **Grafana Alloy** (DaemonSet on AKS + AWS) | Single collector for metrics, logs, and traces |
| **Grafana Cloud Mimir** | Unified metrics store (infrastructure + application) |
| **Grafana Cloud Loki** | Scalable log aggregation with trace correlation |
| **Grafana Cloud Tempo** | Vendor-neutral distributed tracing |
| **Grafana Alerting** | Unified alert rules across all data sources |
| **Grafana OnCall** | Escalation routing (Slack + PagerDuty) |
| **Grafana Cloud SLO** | Error budget tracking and burn-rate alerting |
| **Grafana Dashboards** | 6 dashboards provisioned via Terraform |

**Key outcomes**:
- One collector, one platform, one UI, one query ecosystem
- Cross-signal correlation: metric → log → trace in one click
- SLO-driven reliability management (net new capability)
- Multi-cloud unified view with consistent labeling
- Configuration as code — entire stack reproducible from `make all`

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Validates: Requirements 8.4.*
