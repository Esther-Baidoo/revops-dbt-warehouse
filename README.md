# B2B SaaS Revenue & GTM Data Warehouse (`revops_warehouse`)

An end-to-end Analytics Engineering project built with **dbt** and **Snowflake** that unifies fragmented CRM, Billing, and Product Usage data into a star-schema warehouse to power Go-To-Market (GTM) analytics and customer health scoring.

---

## Business Problem & Objectives
In fast-growing B2B SaaS organizations, customer data is frequently fragmented across disconnected operational systems:
* **CRM (Salesforce):** Contains duplicate account records for the same company domain and inconsistent opportunity entry (e.g., negative deal amounts).
* **Billing (Stripe):** Contains invoices where `crm_account_id` is occasionally missing, requiring fallback resolution via customer email/website domains.
* **Product Telemetry:** Raw, nested JSON event logs (`VARIANT` data) tracking user sessions and feature usage.

This project transforms raw, messy source tables into clean, tested **dimensional and fact models** alongside a unified **`account_health`** mart that flags at-risk accounts based on billing delinquency and product engagement.

---

## Data Architecture & Lineage

The warehouse follows a three-layer dbt architecture (`Staging` → `Intermediate` → `Marts`):

```mermaid
flowchart LR
    subgraph Sources ["Raw Sources (REVOPS_RAW.SOURCES)"]
        S1[(sf_accounts)]
        S2[(sf_opportunities)]
        S3[(stripe_invoices)]
        S4[(product_events)]
    end

    subgraph Staging ["Staging Layer (Views)"]
        STG1[stg_sf__accounts]
        STG2[stg_sf__opportunities]
        STG3[stg_stripe__invoices]
        STG4[stg_products__events]
    end

    subgraph Intermediate ["Intermediate Layer (Views)"]
        INT1[int_account_mapping]
        INT2[int_accounts__deduplicated]
        INT3[int_invoices__account_matched]
    end

    subgraph Marts ["Marts Layer (Tables)"]
        DIM1[dim_accounts]
        FCT1[fct_opportunities]
        FCT2[fct_invoices]
        FCT3[fct_product_usage]
        MART1[account_health]
    end

    S1 --> STG1
    S2 --> STG2
    S3 --> STG3
    S4 --> STG4

    STG1 --> INT1
    STG1 --> INT2
    STG3 & INT1 & INT2 --> INT3

    INT2 --> DIM1
    STG2 & INT1 --> FCT1
    INT3 --> FCT2
    STG4 & INT1 --> FCT3

    DIM1 & FCT1 & FCT2 & FCT3 --> MART1
```

---

## Key Engineering Highlights

### 1. Entity Resolution & Account Deduplication
* **Master Account Mapping (`int_account_mapping` & `int_accounts__deduplicated`):** Deduplicates CRM accounts by `coalesce(website_domain, account_id)` using deterministic window functions (`ORDER BY created_at ASC, account_id ASC`) so every duplicate child account consistently resolves to a single surviving `master_account_id`.
* **Fallback Domain Matching (`int_invoices__account_matched`):** Resolves Stripe invoices to CRM accounts first via `crm_account_id`, falling back to `customer_domain = website_domain` when CRM IDs are null—and flags resolved records via `is_domain_matched` for auditability.

### 2. Semi-Structured JSON Parsing
* **`stg_products__events`:** Extracts nested attributes (`event_id`, `event_timestamp`, `account_id`, `user_email`, `event_type`, `duration_ms`, `is_admin`, `source_app`) directly from Snowflake `VARIANT` JSON payloads (`raw_json`) and computes standardized `duration_seconds`.

### 3. Data Hygiene & Revenue Logic
* **Anomaly Flagging (`stg_sf__opportunities`):** Preserves data integrity by normalizing negative opportunity amounts with `abs(amount)` while flagging records (`had_negative_amount_flag`) for upstream RevOps cleanup.
* **Net ARR Calculation (`fct_opportunities`):** Computes `net_arr_amount` by applying `discount_pct` to `gross_amount` (`round(amount * (1 - coalesce(discount_pct, 0) / 100.0), 2)`) and standardizes `is_closed_won` flags.

### 4. Customer Health Scoring (`account_health`)
Combines pipeline, billing, and product telemetry at the account grain to classify every customer into actionable GTM tiers:
* **`At Risk - Billing`:** Account has `past_due_amount > 0`.
* **`At Risk - Low Usage`:** Account has no recorded product activity (`last_active_at is null`) or `datediff('day', last_active_at, current_timestamp()) > 30`.
* **`Healthy`:** Active product usage within the last 30 days and no past-due invoices.

---

## Data Quality & Testing

Automated dbt tests in `_sources.yml` and `_marts__models.yml` enforce schema integrity, referential consistency, and source freshness across the pipeline:

### Source Freshness & Primary Keys (`_sources.yml`)
* **`sf_opportunities` Freshness:** Monitored via `loaded_at_field: UPDATED_AT` (`warn_after: 24 hours`, `error_after: 48 hours`).
* **Source Uniqueness & Completeness:** `unique` and `not_null` tests on `sf_accounts.ACCOUNT_ID`, `sf_opportunities.OPPORTUNITY_ID`, and `stripe_invoices.INVOICE_ID`.

### Marts Schema & Referential Integrity (`_marts__models.yml`)
* **`dim_accounts`:** `unique` and `not_null` tests on both `account_id` and `website_domain`.
* **`fct_opportunities`:** `unique` and `not_null` on `opportunity_id`; `not_null` and `relationships` (referencing `dim_accounts.account_id`) on `account_id`.
* **`fct_invoices`:** `unique` and `not_null` on `invoice_id`; `relationships` (referencing `dim_accounts.account_id`) on `account_id`.
* **`fct_product_usage`:** `unique` and `not_null` on `event_id`.
* **`account_health`:** `unique` and `not_null` on `account_id`; `accepted_values` test on `account_health_status` validating `['Healthy', 'At Risk - Low Usage', 'At Risk - Billing']`.

---

## Project Structure

```text
revops_warehouse/
├── dbt_project.yml
└── models/
    ├── staging/
    │   ├── _sources.yml
    │   ├── stg_products__events.sql
    │   ├── stg_sf__accounts.sql
    │   ├── stg_sf__opportunities.sql
    │   └── stg_stripe__invoices.sql
    ├── intermediate/
    │   ├── int_account_mapping.sql
    │   ├── int_accounts__deduplicated.sql
    │   └── int_invoices__account_matched.sql
    └── marts/
        ├── _marts__models.yml
        ├── account_health.sql
        ├── dim_accounts.sql
        ├── fct_invoices.sql
        ├── fct_opportunities.sql
        └── fct_product_usage.sql
```

---

## How to Run
1. Configure your Snowflake connection under the `default` profile in dbt Cloud (or `~/.dbt/profiles.yml`).
2. Verify source freshness and build all models and tests:
   ```bash
   dbt source freshness
   dbt build
   ```
