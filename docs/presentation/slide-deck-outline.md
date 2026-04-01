# Ensemble Demo — Slide Deck Outline

> 10 slides covering the 30-min presentation portion (per interview format: 30 min presentation + 20 min demo + 5-10 min Q&A).
> After Slide 10, you switch to Grafana and never return to slides.
> The panel may interrupt with questions at any point — slides are self-contained so you can go off-script and pick back up.
> Design principle: minimal text, maximum visual. You are the narrator — slides are visual anchors.
>
> **Interview requirements covered:**
> 1. Problem overview → Slides 2-5
> 2. Broader ecosystem discussion → Slide 7
> 3. Architectural overview/diagram → Slides 8-9
> 4. Demo addressing problems → Slide 10 → live Grafana
>
> **Audience may include:** VP Infrastructure, Head of Observability, SRE, Developer, OAM, 1-2 OAs, 1 SE/Director.
> Read the room. If heavy on SREs, spend more time on Mimir/PromQL. If VP-heavy, lean on MTTR numbers and cost.

---

## SLIDE 1 — TITLE

**Visual:** Clean, dark background. Your name. Title. Ensemble logo or placeholder.

**Content:**
- Your name
- "Observability Architecture for Ensemble"
- Date

**Time on screen:** 15 seconds. You say "thank you for the opportunity" and immediately move on.

**Notes:** Don't linger. This slide exists so there's something on screen when you start talking. Use the Grafana branded template they linked in the instructions if you want a polished look.

---

## SLIDE 2 — THE BLACK FRIDAY TIMELINE (Cold Open)

**Visual:** Vertical timeline flowing top to bottom. Each step has a short label on the left and a red/yellow/green visibility indicator on the right. This is the cascading failure made visual.

**Content — the timeline steps:**

```
10x Traffic Surge
  → HPA scaling fires                    ❌ INVISIBLE (no K8s event collection)

Database connection pool saturates
  → Host CPU climbing                    ⚠️ PARTIAL (InfluxDB — infra only)

Cart/Checkout latency spikes
  → Application slowdown                 ⚠️ PARTIAL (New Relic — no infra correlation)

Payment service timeouts cascade
  → Errors propagating upstream          ⚠️ PARTIAL (New Relic — no log correlation)

Engineers open 3 UIs to investigate
  → Manual timestamp matching            ❌ NO CORRELATION

Splunk log ingestion lags
  → Critical logs delayed/lost           ❌ UNRELIABLE AT PEAK

MTTR penalty: 80–155 minutes
```

**Design notes:**
- Use red ❌ for invisible, yellow ⚠️ for partial, and make the visibility column the visual punch
- The timeline should feel like a cascade — each step triggers the next
- Bottom of the slide: "80–155 min MTTR penalty from observability gaps alone" in a red callout box

**Teleprompter alignment:** You narrate the Black Friday story while this timeline is on screen. Each step you describe maps to a row. You don't read the slide — you tell the story, and the slide provides the visual structure.

**Time on screen:** 3-4 minutes. This is the longest single slide. You're storytelling.

---

## SLIDE 3 — THREE TOOLS, THREE SILOS

**Visual:** Three columns, each representing a tool. Visually separated with no connections between them. Red-tinted or muted to convey "broken."

**Content:**

| InfluxDB + Telegraf | Splunk | New Relic |
|---|---|---|
| Infra metrics only | Logs only | APM traces only |
| InfluxQL / Flux | SPL | NRQL |
| Kapacitor alerts | Splunk alerts | NR alerts |
| Chronograf dashboards | Splunk dashboards | NR dashboards |

**Below the columns:** "3 UIs. 3 query languages. 3 mental models. Zero integration."

**Design notes:**
- The three columns should look disconnected — no arrows, no lines between them
- Gray or red tint to convey "this is the problem"
- This is a quick visual — you spend 30 seconds on it max

**Teleprompter alignment:** "Ensemble runs three tools today..." — this slide is the visual while you describe the fragmentation.

**Time on screen:** 30-45 seconds.

---

## SLIDE 4 — THE COVERAGE GAP

**Visual:** A 13-row matrix. Rows are observability domains. Columns are the three tools. Cells are ✅, ⚠️, or ❌. The visual punch is the wall of red ❌ marks.

**Content:**

| Domain | InfluxDB | Splunk | New Relic |
|---|:---:|:---:|:---:|
| Infrastructure Metrics | ✅ | ❌ | ❌ |
| Application Metrics (RED) | ❌ | ❌ | ⚠️ |
| Kubernetes Platform Metrics | ⚠️ | ❌ | ❌ |
| Centralized Logging | ❌ | ✅ | ❌ |
| Log-Trace Correlation | ❌ | ❌ | ❌ |
| Distributed Tracing | ❌ | ❌ | ✅ |
| Cross-Signal Correlation | ❌ | ❌ | ❌ |
| Alerting with Escalation | ⚠️ | ⚠️ | ⚠️ |
| SLO/SLI Tracking | ❌ | ❌ | ❌ |
| CDN/Edge Observability | ❌ | ❌ | ❌ |
| Multi-Cloud Unified View | ❌ | ❌ | ❌ |
| Deployment Event Tracking | ❌ | ❌ | ❌ |
| Synthetic Monitoring | ❌ | ❌ | ❌ |

**Below the matrix:** "6 of 13 domains: zero coverage across all three tools."

**Design notes:**
- Make the ❌ cells red-tinted so the visual pattern is immediately obvious — a sea of red
- The three ✅ cells (infra metrics, logging, tracing) should be green but isolated — they don't connect
- This is the "detective evidence" slide

**Teleprompter alignment:** "I assessed coverage across thirteen observability domains. Six of those thirteen have zero coverage..." — you point at the wall of red.

**Time on screen:** 1-2 minutes. Walk through the MELT pillars verbally while this is on screen.

---

## SLIDE 5 — THE THREE CRITICAL GAPS

**Visual:** Three horizontal cards/bars stacked vertically. Each has a gap name, impact description, and MTTR cost in a red badge.

**Content:**

**Gap 1: No Cross-Signal Correlation**
Cannot pivot metric → log → trace in one workflow
`+30–60 min MTTR per incident`

**Gap 2: No SLO / Burn-Rate Alerting**
Threshold-based alerts miss gradual degradation. No early warning.
`+15–30 min late detection`

**Gap 3: No Unified Multi-Cloud View**
AKS and AWS monitored inconsistently. Blind failover risk.
`Unknown — potentially catastrophic`

**Bottom callout:** "Total estimated MTTR penalty: 80–155 min per major incident"

**Design notes:**
- Each gap card should feel like a severity indicator — red for critical
- The MTTR numbers should be the most prominent element on each card
- This is the slide where you plant the thesis

**Teleprompter alignment:** "Let me distill this to the three gaps that matter most..." — you walk through each card. Then deliver the thesis: "The outage wasn't caused by a lack of tools. It was caused by a lack of integration."

**Time on screen:** 1.5-2 minutes.

---

## SLIDE 6 — THE THESIS (Transition Slide)

**Visual:** Single statement on a dark background. Large text. Nothing else.

**Content:**

> "The outage wasn't caused by a lack of tools.
> It was caused by a lack of integration."

**Design notes:**
- This is your pivot slide. Maximum impact, minimum clutter.
- White or light text on dark background
- No logos, no tables, no diagrams. Just the line.
- You pause, deliver it, then move on.

**Teleprompter alignment:** This is the exact moment you say the thesis line. Let it breathe.

**Time on screen:** 10-15 seconds. Pause. Then advance.

---

## SLIDE 7 — GRAFANA CLOUD: OPEN STANDARDS + UNIFIED PLATFORM

**Visual:** Simple two-column layout or a Venn diagram showing the intersection.

**Content:**

Left side: "Open Standards"
- OpenTelemetry (CNCF standard)
- Prometheus metrics format
- Vendor-neutral instrumentation
- "Instrument once, send anywhere"

Right side: "Unified Platform"
- Mimir (metrics) — open source
- Loki (logs) — open source
- Tempo (traces) — open source
- Managed cloud, single UI

Center/intersection: "Grafana Cloud"

**Bottom:** "No lock-in. If you leave in 3 years, your instrumentation doesn't change."

**Design notes:**
- This is the required "where Grafana fits in the ecosystem" framing
- Keep it brief and visual — you spend 60-90 seconds here
- The anti-lock-in message is the key differentiator vs New Relic

**Teleprompter alignment:** "The industry has shifted... OpenTelemetry... Grafana Cloud sits at the intersection..."

**Time on screen:** 60-90 seconds.

---

## SLIDE 8 — PRODUCT MAPPING: WHAT REPLACES WHAT

**Visual:** A table with three columns: Grafana Product, Replaces, Black Friday Pain Point Solved. Lead with Mimir.

**Content:**

| Grafana Product | Replaces | Black Friday Pain Point Solved |
|---|---|---|
| **Mimir** | InfluxDB | "Which service is causing the CPU spike?" — one query instead of two tools |
| **Loki** | Splunk | Logs that don't drop at 10x volume + one-click trace correlation |
| **Tempo** | New Relic | Vendor-neutral traces with log + metric correlation |
| **Alloy** | 3 agents | One collector, consistent labels, zero coverage drift |
| **IRM** (Alerting + OnCall) | 3 alerting systems | One escalation path, deduplication, dashboard deep-links |
| **SLO** | Nothing (new) | Burn-rate alert would have fired 15-30 min before the cascade |
| **Synthetic Monitoring** | Nothing (new) | Proactive detection before real users are affected |

**Design notes:**
- The third column is what makes this different from a generic product slide — every row ties back to Black Friday
- Highlight the Mimir row visually (bold, different color, or larger) since you'll spend the most time on it
- SLO and Synthetic rows should be visually distinct as "net new" — maybe a green "NEW" badge

**Teleprompter alignment:** You walk through each row, spending 60-90 seconds on Mimir (the three points: unified RED+infra, horizontal scale, multi-cluster labels) and 15-30 seconds on each other row.

**Time on screen:** 3-4 minutes. This is the second-longest slide.

---

## SLIDE 9 — PROPOSED ARCHITECTURE

**Visual:** The architecture diagram from `architecture-diagram.md` — rendered as a high-res PNG or SVG via `mmdc -i diagram.mmd -o diagram.png -s 4`. Use the "Proposed Grafana Cloud Architecture (To-Be)" diagram (diagram #2).

**Content:** The rendered Mermaid diagram showing:
- Ensemble infrastructure (AKS + AWS) at top
- Alloy collection layer in the middle
- Grafana Cloud backends (Mimir, Loki, Tempo)
- Dashboards, Alerting, SLO, OnCall
- Replaced tools (InfluxDB, Splunk, New Relic) crossed out at bottom

**Key callouts to add as annotations or overlays (if your slide tool supports it):**
- Arrow from Alloy to all three backends: "One collector → three backends"
- Between Mimir/Loki/Tempo: "Native cross-signal correlation"
- At the bottom: "3 vendors → 1 platform"

**Design notes:**
- This is the one diagram slide. Make it clean and readable.
- If the full diagram is too busy, consider using the simpler "Tool Replacement Summary" diagram (#5) instead — it's cleaner for a slide context
- You walk through the layers verbally: infrastructure → collection → backends → visualization/alerting

**Teleprompter alignment:** "Here's how it all fits together..." — you walk through the four layers while pointing at the diagram.

**Time on screen:** 2-3 minutes.

---

## SLIDE 10 — DEMO ENVIRONMENT + TRANSITION

**Visual:** A simple diagram or text layout showing what you built for the demo. Clean, technical, confidence-building.

**Content:**

**What I built:**
- 5 Go microservices (Frontend, API Gateway, Product Catalog, Cart/Checkout, Payment)
- Each instrumented with OpenTelemetry SDK
- Prometheus /metrics endpoints + structured JSON logs + OTLP traces
- Grafana Alloy as single collector → Grafana Cloud
- k6 load tests: normal, peak (10x), degraded (payment failures)
- 6 dashboards, 5 alert rules, 1 SLO, OnCall routing — all Terraform

**Bottom:** "Everything provisioned from code. Rebuilds from `make all` in under 30 minutes."

**Design notes:**
- This slide builds credibility — you didn't just make slides, you built a working system
- Keep it factual and concise. Bullet points are fine here.
- This is the last slide the audience sees before you switch to Grafana

**Teleprompter alignment:** "I've built a mock version of Ensemble's platform..." — then you say "Let me switch to Grafana" and you're done with slides forever.

**Time on screen:** 60-90 seconds. Then switch to Grafana.

---

## AFTER SLIDE 10 — NO MORE SLIDES

Everything from this point forward happens in Grafana Cloud for the 20-min demo portion.

**Important — role play format:** The panel may ask questions during the demo as if they are Ensemble stakeholders. Stay in character. If a VP asks "what's the cost impact?" — answer with the MTTR and consolidation numbers from your prep. If an SRE asks about PromQL — go deeper in Explore. The audience adaptation notes in your runbook cover this.

**"What would you do with more time?"** — The interview instructions explicitly say to call this out. Cover it verbally during the closing or use the optional slide below.

If you want a closing slide after the demo for the ROI/migration/more-time summary:

---

## SLIDE 11 (OPTIONAL) — CLOSING: ROI + NEXT STEPS

**Visual:** Two-column layout. Left: MTTR savings. Right: consolidation summary.

**Content:**

**Left column — MTTR Reduction per Major Incident:**
- Cross-signal correlation: 30–60 min saved
- SLO burn-rate alerting: 15–30 min saved
- K8s-native visibility: 15–20 min saved
- Unified alerting: 5–15 min saved
- **Total: 65–125 min saved per P1**

**Right column — Consolidation:**
- 3 vendors → 1
- 3 agents → 1
- 3 query languages → 1 ecosystem
- 3 alerting systems → 1
- Net new: SLOs, burn-rate alerts, cross-signal correlation, synthetic monitoring

**Bottom:** "Ensemble doesn't need more tools. They need fewer tools that work together."

**Design notes:**
- Only show this if you come back to slides for the closing. Otherwise just say it verbally.
- The closing line should be the last thing on screen if you use this slide.

---

## SLIDE 12 (OPTIONAL) — WHAT I'D DO WITH MORE TIME

**Visual:** Three items, clean layout. This directly addresses the interview requirement.

**Content:**

1. **Full AKS + AWS deployment** — Alloy as DaemonSet on both clusters with K8s service discovery. Ran locally to keep demo reproducible.
2. **Database-level observability** — PostgreSQL exporter for query-level metrics in Mimir. Slow queries, connection pools, replication lag.
3. **Production Synthetic Monitoring** — k6 checks from Grafana Cloud's global probe network against live endpoints. Closes the CDN/edge gap completely.

**Design notes:**
- This shows self-awareness and depth of thinking
- Keep it brief — 60 seconds max
- The interview instructions say "Be sure to point out what you would have done differently with more time or resources"

---

## SLIDE DESIGN GUIDELINES

**General rules:**
- Dark background (dark gray or navy). Light text. High contrast.
- No more than 20 words of body text per slide (tables excluded).
- One idea per slide. If you're explaining two things, use two slides.
- No animations or transitions. Clean cuts only.
- Use your company/personal branding if you have it. Otherwise keep it minimal.

**Font:**
- Titles: 36-44pt, bold
- Body: 24-28pt, regular
- Table cells: 18-20pt
- Use a clean sans-serif (Inter, Helvetica, SF Pro, or system default)

**Colors:**
- Red for problems/gaps/current state: `#e74c3c`
- Green for solutions/new capabilities: `#27ae60`
- Purple for Mimir: `#7b42bc`
- Blue for Loki: `#2d9cdb`
- Orange for Alloy: `#ff9900`
- Use these sparingly — mostly for table highlights and badges

**Diagrams:**
- Export Mermaid diagrams at 4x scale: `mmdc -i diagram.mmd -o diagram.png -s 4`
- Or use mermaid.live to export SVG
- SVG is preferred if your slide tool supports it (infinite scaling)
