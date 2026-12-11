# Ecommerce Funnel Analysis — GA4 · BigQuery · Tableau

Interactive dashboard for a (fictional) marketing team: where do online-store visitors drop off on the way to a purchase, and how does conversion differ by traffic source, device and landing page?

**🔗 [Interactive dashboard on Tableau Public](https://public.tableau.com/app/profile/natalia.fedotova/viz/Ecommercefunneldashboard_17957289458450/Ecommercefunnel)**  
**🔗 [SQL query in BigQuery](https://console.cloud.google.com/bigquery?sq=804714794985:4d75256c8b5b44efbda8a83bc2121b11)** (Google sign-in required) · [same query in this repo](sql/ecommerce_funnel.sql)

![Dashboard preview](images/dashboard.png)

---

## Business questions

1. What are the main store metrics: sessions, orders, revenue, conversion rate, average order value?
2. At which step of the purchase funnel do we lose most visitors?
3. How does conversion change by traffic source, device / OS and landing page?

## Data

- **Source:** Google Analytics 4 public sample dataset of the Google Merchandise Store — `bigquery-public-data.ga4_obfuscated_sample_ecommerce`
- **Period:** 1 Nov 2020 – 31 Jan 2021 (92 days)
- **Volume:** 4.3 M raw events → **354,857 sessions** after transformation

## Approach

**1. Data exploration (BigQuery).** Profiled event types, the `event_params` structure, device fields and purchase data before building anything. Findings are documented step by step.

**2. Session-level table (SQL).** One row per session, built with CTEs:

| Step | What it does |
|---|---|
| Flatten events | Extracts `ga_session_id`, landing page, source/medium/campaign from the nested `event_params` array |
| Session attributes | Takes the first `session_start` per session (`ROW_NUMBER` + `QUALIFY`) — removes 113 duplicates |
| Traffic source | `session_start` has no source fields in this dataset, so source/medium/campaign are taken **from the earliest event in the session where they are filled**, all three from the same event (`ARRAY_AGG … IGNORE NULLS … LIMIT 1`) |
| Funnel flags | 0/1 per step: `MAX(IF(event_name = …, 1, 0))` |
| Orders & revenue | Purchases de-duplicated by `transaction_id` within a session |

**3. Dashboard (Tableau Public).**
- KPIs: sessions, orders, revenue, purchase CR, average order value
- 7-step funnel and step-to-step conversion
- Daily trend of sessions and CR
- CR by traffic source, by device / OS, top landing pages
- Filters: session start date, medium, campaign, device language; charts also work as interactive filters

## Key findings

| Funnel step | Sessions | % of all sessions | % of previous step |
|---|---:|---:|---:|
| Session start | 354,857 | 100% | — |
| View item | 75,271 | 21.2% | 21.2% |
| Add to cart | 14,909 | 4.2% | 19.8% |
| Begin checkout | 10,853 | 3.1% | 72.8% |
| Add shipping info | 10,853 | 3.1% | 100% |
| Add payment info | 6,663 | 1.9% | 61.4% |
| Purchase | 4,745 | 1.3% | 71.2% |

- **The biggest loss is at the very top:** 79% of sessions never open a product page. Improving product discovery from the home and category pages has the largest potential.
- **Second bottleneck — add to cart:** only 1 in 5 sessions that view a product add it to the cart.
- **Checkout works well once started:** 71% of sessions that reach payment complete the purchase.
- Overall purchase conversion is **1.3%**; revenue **$328,914** from **5,170 orders** (one session can contain several orders, so orders > sessions with a purchase).

## Data limitations

- **27% of sessions have no traffic source** in the data — shown as `(not set)`.
- `(data deleted)` and `<Other>` are values hidden by Google when the dataset was obfuscated.
- `begin_checkout` and `add_shipping_info` always occur together in this dataset, so the two steps are identical.
- The funnel is **open**: each step is counted independently (a session can reach a later step without an earlier one).

## Tools

`BigQuery (Standard SQL)` · `Tableau Public` · `Google Analytics 4 data model`

## Repository structure

```
├── README.md
├── sql/
│   └── ecommerce_funnel.sql   # final query that builds the Tableau dataset
└── images/
    └── dashboard.png          # dashboard screenshot
```

---

*Individual project for the Data Analytics course at GoIT, Dec 2026.*
