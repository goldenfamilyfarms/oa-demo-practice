# Ensemble — Discovery Questions

> **Document Purpose**: Structured discovery questions for the Observability Architect role-play interview with Ensemble. Questions are organized by domain, priority-ordered (1 = highest value), tagged with MELT pillars, and annotated with known pain point context where applicable.

---

## Question Data Model

Each question follows this structure:

```yaml
discovery_question:
  id: string                # e.g., "monitoring-1"
  domain: string            # e.g., "current_monitoring_stack"
  priority: integer         # 1 = highest
  question: string
  follow_ups: string[]
  melt_pillar: "Metrics" | "Logs" | "Traces" | "Events"
  pain_point_context: string | null
  black_friday_related: boolean
```

---

## Domain 1: Current Monitoring Stack

### monitoring-1
- **Priority**: 1
- **MELT Pillar**: Metrics
- **Pain Point**: `tooling_fragmentation` — Three separate tools (InfluxDB, Splunk, New Relic) with no cross-signal correlation
- **Black Friday Related**: Yes

> How do your teams currently correlate signals across InfluxDB, Splunk, and New Relic during an active incident? Walk me through the workflow when a metric anomaly triggers investigation.

**Follow-ups**:
- What is the average time spent context-switching between tools during a P1 incident?
- Have you attempted any integration between these tools (e.g., deep links, shared dashboards, custom scripts)?

### monitoring-2
- **Priority**: 2
- **MELT Pillar**: Metrics
- **Pain Point**: `tooling_fragmentation` — Overlapping capabilities drive cost without unified value
- **Black Friday Related**: No

> What is the total annual cost of ownership across InfluxDB, Splunk, and New Relic — including licensing, infrastructure, and operational overhead for maintaining three separate platforms?

**Follow-ups**:
- Which tool consumes the most operational effort to maintain (upgrades, scaling, troubleshooting)?
- Are there any contract renewal dates approaching that create a natural consolidation window?

### monitoring-3
- **Priority**: 3
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> What retention policies are configured for each tool? How long do you keep metrics in InfluxDB, logs in Splunk, and traces in New Relic?

**Follow-ups**:
- Are retention policies driven by compliance requirements or cost constraints?
- Have you ever needed historical data beyond the current retention window for post-incident analysis?

### monitoring-4
- **Priority**: 4
- **MELT Pillar**: Events
- **Pain Point**: null
- **Black Friday Related**: No

> Who owns each monitoring tool today? Is there a single platform team, or does each tool have a different owner?

**Follow-ups**:
- How are configuration changes to monitoring tools reviewed and deployed?
- Is any of the monitoring configuration managed as code, or is it primarily manual/UI-driven?

---

## Domain 2: Incident Management

### incident-1
- **Priority**: 1
- **MELT Pillar**: Events
- **Pain Point**: `recent_outage` — Black Friday outage exposed gaps in incident detection and response
- **Black Friday Related**: Yes

> Walk me through the Black Friday outage timeline. What was the first signal that something was wrong, which tool surfaced it, and how long from first alert to resolution?

**Follow-ups**:
- Was the initial alert actionable, or did it require significant investigation to understand the scope?
- At what point did the team realize this was a cascading failure rather than an isolated service issue?
- Was there a formal post-incident review? What were the top three action items?

### incident-2
- **Priority**: 2
- **MELT Pillar**: Events
- **Pain Point**: `recent_outage` — Fragmented alerting likely delayed coordinated response
- **Black Friday Related**: Yes

> How are alerts from InfluxDB, Splunk, and New Relic routed today? Is there a unified on-call rotation, or does each tool alert different teams?

**Follow-ups**:
- Do you use a dedicated incident management platform (PagerDuty, Opsgenie, etc.) that aggregates alerts from all three tools?
- During the Black Friday outage, how many separate alerts fired across all tools, and were any of them duplicates or noise?

### incident-3
- **Priority**: 3
- **MELT Pillar**: Traces
- **Pain Point**: null
- **Black Friday Related**: No

> What does your current escalation path look like? When a P1 is declared, who gets paged, what runbooks exist, and how is communication coordinated?

**Follow-ups**:
- Are runbooks linked to specific alerts, or are they general-purpose documents?
- How often are runbooks reviewed and updated?

### incident-4
- **Priority**: 4
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> What is your current MTTR for P1 incidents? How does that compare to your target?

**Follow-ups**:
- Do you track MTTR formally, or is it estimated after the fact?
- What percentage of MTTR is typically spent on detection vs. diagnosis vs. remediation?

---

## Domain 3: Deployment Pipeline

### deployment-1
- **Priority**: 1
- **MELT Pillar**: Events
- **Pain Point**: null
- **Black Friday Related**: No

> What does your deployment pipeline look like? How do changes get from a developer's branch to production on AKS and AWS?

**Follow-ups**:
- Are deployments to AKS and AWS synchronized, or can they drift independently?
- What is your typical deployment frequency (daily, weekly, per-sprint)?

### deployment-2
- **Priority**: 2
- **MELT Pillar**: Metrics
- **Pain Point**: `recent_outage` — Lack of deployment observability may have contributed to outage
- **Black Friday Related**: Yes

> Do you have deployment markers or annotations in any of your monitoring tools? Can you correlate a metric change with a specific deployment?

**Follow-ups**:
- During the Black Friday period, were any deployments or config changes pushed that may have contributed to the outage?
- Is there an automated rollback mechanism triggered by health checks or error rate thresholds?

### deployment-3
- **Priority**: 3
- **MELT Pillar**: Traces
- **Pain Point**: null
- **Black Friday Related**: No

> How do you validate a deployment is healthy after rollout? What signals do you check, and how quickly can you detect a bad deploy?

**Follow-ups**:
- Do you use canary deployments, blue-green, or rolling updates?
- Is there any automated post-deployment validation (smoke tests, synthetic checks)?

### deployment-4
- **Priority**: 4
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> Is there a deployment freeze policy for high-traffic events like Black Friday? How far in advance is it enforced?

**Follow-ups**:
- What is the exception process for emergency deployments during a freeze?

---

## Domain 4: Infrastructure Topology

### infra-1
- **Priority**: 1
- **MELT Pillar**: Metrics
- **Pain Point**: `scaling_concerns` — Multi-cloud topology creates observability blind spots
- **Black Friday Related**: Yes

> How is traffic distributed between the AKS primary cluster and the AWS secondary environment? Is AWS active-active, active-passive, or geographic-based routing?

**Follow-ups**:
- What triggers failover to AWS? Is it automated or manual?
- During the Black Friday outage, did traffic fail over to AWS, and if so, did you have visibility into the secondary environment?

### infra-2
- **Priority**: 2
- **MELT Pillar**: Metrics
- **Pain Point**: `scaling_concerns` — HPA and capacity planning gaps during peak traffic
- **Black Friday Related**: Yes

> What is your current auto-scaling configuration? Which services have HPA enabled, and what are the scaling triggers and limits?

**Follow-ups**:
- During Black Friday, did any services hit their scaling ceiling (max replicas)?
- How do you monitor HPA scaling decisions and node pool capacity in real time?

### infra-3
- **Priority**: 3
- **MELT Pillar**: Metrics
- **Pain Point**: null
- **Black Friday Related**: No

> What does your Kubernetes node pool configuration look like? How many nodes, what instance types, and is there node auto-provisioning enabled?

**Follow-ups**:
- Are node pools shared across services, or do you use dedicated pools for critical workloads (e.g., payment, checkout)?
- What is your current cluster utilization at steady state vs. peak?

### infra-4
- **Priority**: 4
- **MELT Pillar**: Metrics
- **Pain Point**: null
- **Black Friday Related**: No

> What CDN provider do you use, and how is it configured? Do you have visibility into CDN cache hit rates, origin pull latency, and edge error rates?

**Follow-ups**:
- Is CDN performance data integrated into any of your current monitoring tools?
- Have you experienced CDN-related issues (cache invalidation storms, origin overload) during traffic spikes?

---

## Domain 5: Application Architecture

### app-1
- **Priority**: 1
- **MELT Pillar**: Traces
- **Pain Point**: `recent_outage` — Cascading failures across services during Black Friday
- **Black Friday Related**: Yes

> Can you trace a single customer request end-to-end — from the frontend through the API gateway, to product catalog or checkout, to payment, and back? Where does trace visibility break down?

**Follow-ups**:
- Are all services instrumented with New Relic agents, or are some services uninstrumented?
- Do traces propagate context headers (e.g., W3C traceparent) consistently across all service-to-service calls?

### app-2
- **Priority**: 2
- **MELT Pillar**: Traces
- **Pain Point**: null
- **Black Friday Related**: Yes

> What are the critical request paths for revenue? Which service chains must be healthy for a customer to complete a purchase?

**Follow-ups**:
- Is the checkout → payment → database path the most latency-sensitive chain?
- Are there any synchronous dependencies that could become bottlenecks under load (e.g., payment gateway timeouts)?

### app-3
- **Priority**: 3
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> What logging standards are in place across services? Is log output structured (JSON), and do logs include correlation IDs that map to traces?

**Follow-ups**:
- Are log levels consistent across services (e.g., does every service use the same severity levels)?
- Is there any log sampling in place, or do all services emit logs at full volume?

### app-4
- **Priority**: 4
- **MELT Pillar**: Metrics
- **Pain Point**: null
- **Black Friday Related**: No

> Do your services expose application-level metrics (request rate, error rate, latency percentiles) in addition to the infrastructure metrics collected by InfluxDB?

**Follow-ups**:
- Are any services exposing Prometheus-format metrics today?
- Is there a standard metrics library or middleware used across services?

---

## Domain 6: SLOs / SLIs

### slo-1
- **Priority**: 1
- **MELT Pillar**: Metrics
- **Pain Point**: `tooling_fragmentation` — No SLO/SLI framework exists across any of the three tools
- **Black Friday Related**: Yes

> Do you have any formal SLOs defined today — even informal targets like "checkout should respond in under 2 seconds" or "99.9% availability"?

**Follow-ups**:
- If SLOs exist informally, who defined them and how are they measured?
- Is there any error budget tracking or burn-rate alerting in place?

### slo-2
- **Priority**: 2
- **MELT Pillar**: Metrics
- **Pain Point**: `recent_outage` — Without SLOs, the Black Friday outage had no early burn-rate warning
- **Black Friday Related**: Yes

> If you had an error budget for the checkout service, how much of it would the Black Friday outage have consumed? Would a burn-rate alert have fired before the outage became customer-visible?

**Follow-ups**:
- What availability target would stakeholders consider acceptable for the checkout flow?
- How would you want to be notified when error budget is being consumed faster than expected?

### slo-3
- **Priority**: 3
- **MELT Pillar**: Metrics
- **Pain Point**: null
- **Black Friday Related**: No

> Which services would you prioritize for SLO coverage first? Is checkout the most critical, or are there other services with higher business impact?

**Follow-ups**:
- Are there external SLAs with payment providers or partners that drive internal reliability targets?
- How do you currently report on service reliability to leadership?

### slo-4
- **Priority**: 4
- **MELT Pillar**: Events
- **Pain Point**: null
- **Black Friday Related**: No

> How do you currently decide whether to invest engineering time in reliability vs. new features? Is there a data-driven framework, or is it reactive?

**Follow-ups**:
- Would an error budget policy (e.g., "if budget is exhausted, freeze features and focus on reliability") be culturally acceptable?

---

## Domain 7: Team Structure

### team-1
- **Priority**: 1
- **MELT Pillar**: Events
- **Pain Point**: `tooling_fragmentation` — Fragmented tools likely mean fragmented ownership and on-call
- **Black Friday Related**: No

> How is the engineering organization structured? Is there a dedicated platform/SRE team, or do service teams own their own infrastructure and monitoring?

**Follow-ups**:
- How many engineers are involved in maintaining the three monitoring tools (InfluxDB, Splunk, New Relic)?
- Is there a central observability team, or is monitoring responsibility distributed across service teams?

### team-2
- **Priority**: 2
- **MELT Pillar**: Events
- **Pain Point**: null
- **Black Friday Related**: Yes

> Who was in the incident response room during the Black Friday outage? Was it a cross-functional team, or primarily one group?

**Follow-ups**:
- Did the incident response require expertise across all three monitoring tools, and was that expertise available on-call?
- How did teams communicate during the incident (Slack war room, bridge call, etc.)?

### team-3
- **Priority**: 3
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> What is the current on-call rotation structure? How many teams have separate on-call schedules?

**Follow-ups**:
- Is on-call burden evenly distributed, or are certain teams disproportionately paged?
- What is the average number of pages per on-call shift?

---

## Domain 8: Business Priorities

### business-1
- **Priority**: 1
- **MELT Pillar**: Metrics
- **Pain Point**: `recent_outage` — Black Friday outage had direct revenue and reputational impact
- **Black Friday Related**: Yes

> What was the estimated revenue impact of the Black Friday outage? How has it affected leadership's appetite for investing in observability improvements?

**Follow-ups**:
- Is there an approved budget for observability tooling consolidation, or is this still in the proposal stage?
- What is the timeline expectation — is this a "fix before next Black Friday" initiative?

### business-2
- **Priority**: 2
- **MELT Pillar**: Events
- **Pain Point**: `scaling_concerns` — Upcoming peak events require confidence in scaling and monitoring
- **Black Friday Related**: Yes

> What are the upcoming peak traffic events on the calendar? Is Black Friday the only major event, or are there other sales, product launches, or seasonal peaks?

**Follow-ups**:
- What traffic multiplier do you plan for during peak events (e.g., 5x, 10x normal)?
- Is there a formal readiness review process before peak events?

### business-3
- **Priority**: 3
- **MELT Pillar**: Metrics
- **Pain Point**: null
- **Black Friday Related**: No

> What does success look like for this observability initiative? If we fast-forward 6 months, what outcomes would make leadership consider this a win?

**Follow-ups**:
- Is the primary goal reducing MTTR, reducing tooling cost, improving developer experience, or all of the above?
- Are there specific KPIs or metrics that leadership tracks for platform reliability?

### business-4
- **Priority**: 4
- **MELT Pillar**: Events
- **Pain Point**: null
- **Black Friday Related**: No

> Are there any compliance or regulatory requirements that affect your observability strategy (e.g., PCI-DSS for payment data, data residency requirements)?

**Follow-ups**:
- Do any of these requirements constrain where telemetry data can be stored or processed?
- Are there audit trail requirements that affect log retention policies?

---

## Domain 9: Data and Database Observability

### data-1
- **Priority**: 1
- **MELT Pillar**: Metrics
- **Pain Point**: `recent_outage` — Database saturation may have contributed to cascading failures
- **Black Friday Related**: Yes

> What visibility do you have into database performance today? Are you monitoring query latency, connection pool utilization, replication lag, and lock contention?

**Follow-ups**:
- During the Black Friday outage, was the database a contributing factor (e.g., connection exhaustion, slow queries)?
- Are database metrics collected by InfluxDB, or is there a separate monitoring path?

### data-2
- **Priority**: 2
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> Are slow query logs enabled and collected? What is the threshold for a "slow query," and where do those logs go?

**Follow-ups**:
- Is there any query performance analysis tooling in place (e.g., pg_stat_statements)?
- How do you identify and remediate problematic queries before they impact production?

### data-3
- **Priority**: 3
- **MELT Pillar**: Metrics
- **Pain Point**: `scaling_concerns` — Database is often the hardest tier to scale horizontally
- **Black Friday Related**: Yes

> What is your database scaling strategy for peak traffic? Do you use read replicas, connection pooling (PgBouncer), or caching layers to offload the primary?

**Follow-ups**:
- What is the current connection pool size, and has it ever been exhausted during peak traffic?
- Is there a caching layer (Redis) in front of the database for hot-path reads (product catalog, inventory)?

---

## Domain 10: Security and Compliance Observability

### security-1
- **Priority**: 1
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> Do you have security-focused observability today — audit logs, access logs, anomaly detection for unusual traffic patterns or authentication failures?

**Follow-ups**:
- Are security events correlated with application and infrastructure telemetry, or are they in a separate SIEM?
- Is there any automated threat detection or alerting based on log patterns?

### security-2
- **Priority**: 2
- **MELT Pillar**: Events
- **Pain Point**: null
- **Black Friday Related**: Yes

> During the Black Friday outage, was there any concern that the incident could have been caused by or exacerbated by a security event (DDoS, credential stuffing, bot traffic)?

**Follow-ups**:
- Do you have rate limiting or bot detection at the CDN/edge layer?
- Can you distinguish between legitimate traffic surges and malicious traffic in your current monitoring?

### security-3
- **Priority**: 3
- **MELT Pillar**: Logs
- **Pain Point**: null
- **Black Friday Related**: No

> How do you handle PCI-DSS compliance for payment-related telemetry? Are there data masking or redaction rules applied to logs and traces that contain payment information?

**Follow-ups**:
- Does your current Splunk configuration have field-level access controls for sensitive data?
- Would moving to a consolidated platform require re-certification or compliance review?

---

## Black Friday Deep-Dive Questions

These questions are specifically designed to extract maximum insight from the Black Friday outage incident. They cut across multiple domains and should be woven into the discovery conversation at the appropriate moments.

### bf-1
- **Priority**: 1
- **MELT Pillar**: Events
- **Pain Point**: `recent_outage`
- **Domain**: Cross-cutting (Incident Management + Application Architecture)

> Reconstruct the Black Friday failure cascade for me. Which service failed first, what was the propagation path, and which downstream services were affected?

**Follow-ups**:
- Was the root cause a single service failure, infrastructure capacity exhaustion, or an external dependency (payment gateway)?
- At what traffic level did the system begin to degrade — was it at the expected peak, or earlier than anticipated?

### bf-2
- **Priority**: 2
- **MELT Pillar**: Logs
- **Pain Point**: `recent_outage`
- **Domain**: Cross-cutting (Monitoring Stack + Incident Management)

> During the outage, which monitoring tool provided the first actionable signal? Was it an InfluxDB metric alert, a Splunk log pattern, or a New Relic APM anomaly?

**Follow-ups**:
- How long after the first customer impact did the first alert fire?
- Were there earlier warning signals in any tool that were missed or not configured as alerts?

### bf-3
- **Priority**: 3
- **MELT Pillar**: Metrics
- **Pain Point**: `scaling_concerns`
- **Domain**: Cross-cutting (Infrastructure + Business Priorities)

> What capacity planning was done before Black Friday? Were load tests run, and if so, did the test scenarios match what actually happened?

**Follow-ups**:
- What was the gap between the load test peak and the actual Black Friday peak?
- Were there any infrastructure changes (node pool scaling, HPA adjustments) made specifically for Black Friday preparedness?

### bf-4
- **Priority**: 4
- **MELT Pillar**: Traces
- **Pain Point**: `recent_outage`
- **Domain**: Cross-cutting (Application Architecture + SLOs)

> If you could replay the Black Friday outage with perfect observability — unified metrics, logs, and traces with full correlation — what would you want to see on a single dashboard?

**Follow-ups**:
- What three signals, if you had them in real time, would have cut your MTTR in half?
- Would a checkout SLO burn-rate alert have given you earlier warning than the alerts that actually fired?

---

## Summary Statistics

| Metric | Count |
|---|---|
| **Total Domains** | 10 |
| **Total Primary Questions** | 37 |
| **Total Follow-up Questions** | 72 |
| **Questions with Pain Point Annotations** | 16 |
| **Black Friday Related Questions** | 18 |
| **MELT Pillar Distribution** | Metrics: 16, Logs: 7, Traces: 5, Events: 9 |

### Pain Point Coverage

| Pain Point | Questions Annotated |
|---|---|
| `tooling_fragmentation` | monitoring-1, monitoring-2, slo-1, team-1 |
| `recent_outage` | incident-1, incident-2, deployment-2, app-1, slo-2, business-1, data-1, bf-1, bf-2, bf-4 |
| `scaling_concerns` | infra-1, infra-2, business-2, data-3, bf-3 |

### MELT Pillar by Domain

| Domain | Metrics | Logs | Traces | Events |
|---|:---:|:---:|:---:|:---:|
| Current Monitoring Stack | 2 | 1 | — | 1 |
| Incident Management | — | 1 | 1 | 2 |
| Deployment Pipeline | 1 | 1 | 1 | 1 |
| Infrastructure Topology | 4 | — | — | — |
| Application Architecture | 1 | 1 | 2 | — |
| SLOs / SLIs | 3 | — | — | 1 |
| Team Structure | — | 1 | — | 2 |
| Business Priorities | 1 | — | — | 3 |
| Data & Database | 2 | 1 | — | — |
| Security & Compliance | — | 2 | — | 1 |
| Black Friday Deep-Dive | 1 | 1 | 1 | 1 |

---

*Document generated as part of the Ensemble Observability Architect engagement preparation. Questions are designed for a 90-minute discovery role-play and should be adapted based on conversation flow.*
