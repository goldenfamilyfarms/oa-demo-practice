# Ensemble — Incident Response Runbook: Grafana Cloud Workflow

> **Document Purpose**: Incident response runbook demonstrating how Grafana Cloud improves every phase of incident response compared to Ensemble's current fragmented tooling (InfluxDB, Splunk, New Relic). Each phase contrasts the current workflow with the Grafana Cloud workflow to highlight concrete improvements.

---

## Runbook Metadata

| Field | Value |
|---|---|
| **Runbook ID** | RB-001 |
| **Title** | Service Degradation — Elevated Error Rate |
| **Severity Trigger** | Critical — error rate > 1% over 5 minutes |
| **Services Affected** | Any (template applies to all services; examples use checkout/payment) |
| **Last Updated** | Generated for Observability Architect interview demo |
| **Owner** | On-call SRE team |

---

## Incident Scenario

A customer-facing service (e.g., checkout) experiences elevated error rates during a traffic surge. The error rate exceeds the 1% threshold over a 5-minute window, triggering a critical alert. The on-call engineer must detect, triage, investigate, escalate, resolve, and review the incident.

This scenario mirrors the Black Friday outage pattern: traffic surge → service degradation → cascading failure.

---

## Phase 1: Detection — Alert Fires

### Current Workflow (Fragmented Tooling)

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Kapacitor fires CPU threshold alert (infrastructure symptom) | InfluxDB / Kapacitor | T+0 |
| 2 | Splunk fires log-based alert for error keyword spike | Splunk | T+2 min (ingestion lag) |
| 3 | New Relic fires APM error rate alert | New Relic | T+1 min |
| 4 | Engineer receives 3 separate notifications from 3 channels with 3 severity scales | Slack / Email / PagerDuty (fragmented) | T+0 to T+3 min |
| 5 | Engineer must determine: are these the same incident or three separate issues? | Manual correlation | T+5 min |

**Problems**:
- Three alerts for one incident — no deduplication
- Different severity scales across tools — unclear priority
- No single place to see "what is currently broken"
- Splunk alert delayed by ingestion lag during peak volume
- Engineer wastes 5 minutes just determining this is one incident, not three

### Grafana Cloud Workflow

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Grafana Alerting fires "High Error Rate" alert: `rate(http_requests_total{status=~"5.."}[5m]) / rate(http_requests_total[5m]) > 0.01` | Grafana Alerting | T+0 |
| 2 | OnCall routes alert to Slack (all alerts) AND PagerDuty (critical severity) | Grafana OnCall | T+0 |
| 3 | Alert notification includes dashboard deep-link to Service RED Metrics dashboard | Grafana OnCall | T+0 |
| 4 | Engineer receives one unified notification with clear severity and a direct link to investigate | Slack + PagerDuty | T+0 |

**Improvements**:
- One alert, one notification thread, one severity scale
- Dashboard deep-link in the alert — one click to context
- No deduplication guesswork
- No ingestion lag — Mimir metrics are near-real-time
- **Time saved: ~5 minutes**

**Navigation**: Click the `dashboard_url` link in the Slack/PagerDuty notification → opens Service RED Metrics dashboard directly.

---

## Phase 2: Initial Triage — Assess Scope and Impact

### Current Workflow (Fragmented Tooling)

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Open InfluxDB/Chronograf — check infrastructure metrics (CPU, memory, disk) | InfluxDB | T+5 min |
| 2 | Open Splunk — search for error logs across services | Splunk | T+8 min |
| 3 | Open New Relic — check APM error rates and service map | New Relic | T+10 min |
| 4 | Manually correlate: "CPU is high on node X" + "errors from service Y" + "traces show timeout on service Z" | Manual (3 browser tabs) | T+15 min |
| 5 | Determine which service is the origin of the degradation | Manual analysis | T+20 min |

**Problems**:
- Three UIs, three logins, three query languages
- No unified view of "which services are affected"
- Manual timestamp correlation across tools
- Different label schemas — `host` in InfluxDB, `source` in Splunk, `appName` in New Relic
- 15–20 minutes before the engineer has a coherent picture

### Grafana Cloud Workflow

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Open Executive Overview dashboard (from alert deep-link or bookmarks) | Grafana | T+1 min |
| 2 | Check Service Health Grid — identify which services show red/yellow | Grafana (Mimir) | T+1 min |
| 3 | Check Error Rate % panel — confirm scope (single service or cascading) | Grafana (Mimir) | T+2 min |
| 4 | Check p95/p99 latency panels — identify latency degradation pattern | Grafana (Mimir) | T+2 min |
| 5 | Use `service` dropdown on Service RED Metrics dashboard to compare affected services | Grafana (Mimir) | T+3 min |

**Improvements**:
- One UI, one login, consistent labels across all signals
- Service Health Grid answers "what is broken" in seconds
- Error rate and latency panels show scope immediately
- Template variables allow rapid service-by-service comparison
- **Time saved: ~15 minutes**

**Navigation**:
1. Dashboards → Ensemble Demo → Executive Overview (`/d/executive-overview/executive-overview`)
2. Dashboards → Ensemble Demo → Service RED Metrics (`/d/service-red-metrics/service-red-metrics`)
3. Use the `service` dropdown at the top to select affected services

---

## Phase 3: Investigation — Cross-Signal Correlation

### Current Workflow (Fragmented Tooling)

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | In New Relic, find slow/error traces for the affected service | New Relic | T+20 min |
| 2 | Note the timestamp and service name from the trace | Manual | T+22 min |
| 3 | Switch to Splunk — search for logs matching the timestamp and service | Splunk (SPL query) | T+25 min |
| 4 | If Splunk ingestion is lagged (peak traffic), logs may not be available yet | Splunk | T+25 min (blocked) |
| 5 | Switch to InfluxDB — check infrastructure metrics for the same time window | InfluxDB (InfluxQL) | T+28 min |
| 6 | Manually piece together: trace shows payment timeout → logs show connection refused → metrics show DB CPU at 100% | Manual correlation | T+35 min |
| 7 | Hypothesis formed: database connection pool exhaustion causing payment timeouts | Manual analysis | T+40 min |

**Problems**:
- Three tools, three query languages, manual timestamp matching
- Splunk log lag during peak traffic — critical evidence unavailable
- No way to click from a trace to the corresponding logs
- No way to click from a metric anomaly to the related traces
- 20+ minutes of manual correlation work

### Grafana Cloud Workflow

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | From Service RED dashboard, identify payment service as the degraded service | Grafana (Mimir) | T+3 min |
| 2 | Click into Explore → select `grafanacloud-traces` → filter: `service=payment, status=error` | Grafana (Tempo) | T+4 min |
| 3 | Open an error trace → span waterfall shows: `cart-checkout → payment → timeout` | Grafana (Tempo) | T+5 min |
| 4 | Click the **Logs** icon on the payment span → Loki shows the corresponding log lines for this trace | Grafana (Loki) | T+5 min |
| 5 | Log line shows: `"error": "connection refused", "downstream": "database:5432"` | Grafana (Loki) | T+6 min |
| 6 | Switch to Infrastructure dashboard → filter by database pod → CPU at 100%, connection pool exhausted | Grafana (Mimir) | T+7 min |
| 7 | Hypothesis confirmed: database connection pool exhaustion → payment timeouts → checkout failures | Grafana | T+8 min |

**Improvements**:
- Metric → trace → log correlation in clicks, not manual searches
- No log ingestion lag — Loki handles peak volume
- Trace-to-log link via trace ID — one click
- Metric exemplars link to specific traces — one click
- Consistent labels across all signals — no manual mapping
- **Time saved: ~30 minutes**

**Navigation**:
1. Left sidebar → Explore → Data source: `grafanacloud-traces`
2. Query: `{resource.service.name="payment"} && status=error`
3. Click a trace → span waterfall view
4. Click Logs icon on a span → shows Loki log lines for that trace ID
5. Dashboards → Ensemble Demo → Infrastructure (`/d/infrastructure/infrastructure`)

---

## Phase 4: Escalation — OnCall Routing

### Current Workflow (Fragmented Tooling)

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Engineer determines this needs escalation to the database team | Manual decision | T+40 min |
| 2 | Check: who is on call for database? (No unified on-call schedule across tools) | Manual / separate on-call tool | T+42 min |
| 3 | Manually notify the database on-call via Slack DM or phone | Slack / Phone | T+45 min |
| 4 | Share context: copy-paste screenshots from 3 tools, explain the correlation manually | Slack | T+50 min |

**Problems**:
- No unified escalation path
- Context sharing requires manual screenshots and explanations
- No way to share a single link that shows the full picture
- Escalation adds 10+ minutes of coordination overhead

### Grafana Cloud Workflow

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | In the OnCall incident thread (Slack), add a note: "Root cause: DB connection pool exhaustion" | Grafana OnCall | T+8 min |
| 2 | Escalate to database team via OnCall escalation policy | Grafana OnCall | T+9 min |
| 3 | OnCall notifies the database on-call engineer via Slack + PagerDuty | Grafana OnCall | T+9 min |
| 4 | Share the dashboard deep-link — the escalation target sees the same dashboards with the same time range | Grafana | T+9 min |

**Improvements**:
- Unified escalation policy — one click to escalate
- Dashboard deep-links provide full context — no screenshots needed
- OnCall incident thread keeps all communication in one place
- Escalation target sees the same data, same labels, same time range
- **Time saved: ~10 minutes**

**Navigation**:
1. Left sidebar → Alerting → Alert rules → click the firing alert
2. Or: from the OnCall Slack notification → click "View in Grafana"
3. Escalation: OnCall → Escalation Policies → trigger next step

---

## Phase 5: Resolution

### Current Workflow (Fragmented Tooling)

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Database team increases connection pool size / restarts database | kubectl / database admin | T+55 min |
| 2 | Check InfluxDB — is CPU dropping? | InfluxDB | T+60 min |
| 3 | Check Splunk — are error logs stopping? | Splunk | T+62 min |
| 4 | Check New Relic — are traces showing success? | New Relic | T+65 min |
| 5 | Confirm resolution across all three tools | Manual | T+70 min |

**Problems**:
- Resolution verification requires checking three tools
- No single view that confirms "the incident is over"
- If Splunk is still lagged, error logs may continue appearing after the fix — creating false signals

### Grafana Cloud Workflow

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Database team increases connection pool size / restarts database | kubectl / database admin | T+12 min |
| 2 | Watch Executive Overview dashboard — error rate dropping, latency recovering | Grafana (Mimir) | T+13 min |
| 3 | Check Service RED dashboard for payment service — errors returning to baseline | Grafana (Mimir) | T+14 min |
| 4 | Check SLO dashboard — error budget burn rate returning to normal | Grafana (SLO) | T+14 min |
| 5 | Confirm resolution: all signals green on one dashboard | Grafana | T+15 min |

**Improvements**:
- One dashboard confirms resolution across all signals
- SLO burn rate shows whether the incident is truly over or still degrading
- No lag in verification — metrics update in near-real-time
- **Time saved: ~10 minutes**

**Navigation**:
1. Dashboards → Ensemble Demo → Executive Overview — watch error rate and latency panels
2. Dashboards → Ensemble Demo → Service RED Metrics → select `payment` — confirm errors returning to baseline
3. Left sidebar → SLO → Checkout Service Availability — confirm burn rate normalizing

---

## Phase 6: Post-Incident Review

### Current Workflow (Fragmented Tooling)

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Gather data from InfluxDB — export metric graphs for the incident window | InfluxDB / Chronograf | Post-incident |
| 2 | Gather data from Splunk — export log search results | Splunk | Post-incident |
| 3 | Gather data from New Relic — export trace summaries | New Relic | Post-incident |
| 4 | Manually assemble a timeline from three data sources | Google Docs / Confluence | Post-incident |
| 5 | Attempt to reconstruct the correlation that was done manually during the incident | Manual | Post-incident |

**Problems**:
- Post-incident data gathering requires exporting from three tools
- Timeline reconstruction is manual and error-prone
- No shared time-range view across all signals
- The correlation work done during the incident is lost — must be recreated for the review

### Grafana Cloud Workflow

| Step | Action | Tool | Time |
|---|---|---|---|
| 1 | Open any Grafana dashboard → set time range to the incident window | Grafana | Post-incident |
| 2 | All signals (metrics, logs, traces) are visible in the same time range | Grafana | Post-incident |
| 3 | Use Grafana annotations to mark incident start, root cause identified, and resolution | Grafana | Post-incident |
| 4 | Share dashboard links with the incident time range embedded in the URL | Grafana | Post-incident |
| 5 | SLO dashboard shows error budget impact: "This incident consumed X minutes of our monthly budget" | Grafana (SLO) | Post-incident |

**Improvements**:
- One platform, one time range, all signals visible together
- Dashboard URLs with embedded time ranges are shareable — everyone sees the same data
- Annotations mark key incident milestones directly on the graphs
- SLO impact quantifies the incident in business terms ("we used 15 of our 43 monthly budget minutes")
- No manual data export or timeline assembly

**Navigation**:
1. Any dashboard → click the time picker → select custom range covering the incident
2. Share → Copy link (includes time range in URL parameters)
3. SLO → Checkout Service Availability → review error budget consumption for the incident period

---

## Timeline Comparison Summary

| Phase | Current Workflow | Grafana Cloud | Time Saved |
|---|---|---|---|
| **Detection** | T+5 min (3 alerts, manual dedup) | T+0 min (1 alert, deep-link) | ~5 min |
| **Triage** | T+20 min (3 UIs, manual correlation) | T+3 min (1 UI, health grid) | ~15 min |
| **Investigation** | T+40 min (3 tools, manual trace-log-metric correlation) | T+8 min (click-through correlation) | ~30 min |
| **Escalation** | T+50 min (manual routing, screenshot sharing) | T+9 min (OnCall policy, dashboard links) | ~10 min |
| **Resolution** | T+70 min (verify across 3 tools) | T+15 min (verify on 1 dashboard) | ~10 min |
| **Total** | **~70 min** | **~15 min** | **~55 min** |

**MTTR reduction: ~55 minutes per incident of this type.**

This aligns with the gap analysis estimate of 65–125 minutes MTTR reduction per P1 incident (the range accounts for more complex multi-service cascading failures).

---

## SLO Integration — Early Warning

The runbook above describes reactive incident response (alert fires → investigate → resolve). Grafana Cloud SLO adds a proactive layer:

| Signal | What It Detects | When It Fires | Advantage Over Threshold Alerts |
|---|---|---|---|
| **Fast burn (5m window)** | Rapid error rate spike — error budget will exhaust within hours | Minutes after degradation begins | Fires before static threshold alerts; accounts for error budget context |
| **Slow burn (1h window)** | Gradual degradation — error rate elevated but below threshold | 30–60 min into a slow degradation | Catches the "slow bleed" that threshold alerts miss entirely |

**Black Friday relevance**: The outage likely had a slow-burn phase (gradual latency increase, slowly rising error rate) before the cascading failure. A burn-rate alert on the checkout SLO would have fired 15–30 minutes before the threshold-based alerts, giving the team time to investigate and mitigate before customer impact became severe.

---

## Runbook Checklist — Quick Reference

For on-call engineers, the condensed workflow:

1. **Alert fires** → click the dashboard deep-link in the Slack/PagerDuty notification
2. **Triage** → Executive Overview → Service Health Grid → identify affected services
3. **Investigate** → Service RED dashboard → Explore (traces) → click Logs icon on error span → Infrastructure dashboard for resource metrics
4. **Escalate** → OnCall → escalation policy → share dashboard link
5. **Resolve** → apply fix → watch Executive Overview for recovery → check SLO burn rate
6. **Review** → set time range to incident window → share dashboard URLs → quantify SLO impact

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Validates: Requirements 8.6.*
