# revops_warehouse

A dbt + Snowflake warehouse modeling B2B SaaS CRM, billing, and product telemetry data into a star schema for revenue reporting and account health tracking.

## Overview
This project models four raw source tables (`sf_accounts`, `sf_opportunities`, `stripe_invoices`, and `product_events`) across staging, intermediate, and mart layers to solve a few common RevOps data issues:

* **Duplicate CRM accounts:** Multiple Salesforce account records sharing the same `website_domain` are deduplicated to a single `master_account_id` (`ORDER BY created_at ASC, account_id ASC`).
* **Unlinked billing records:** Stripe invoices missing a `crm_account_id` fall back to matching on `customer_domain = website_domain` and get flagged via `is_domain_matched`.
* **Nested product logs:** Raw JSON payloads (`VARIANT`) in `product_events` are parsed into typed columns in staging.
* **Negative opportunity amounts:** Standardized using `abs(amount)` in staging while preserving an audit flag (`had_negative_amount_flag`).

## Lineage

```mermaid
flowchart LR
    subgraph Sources ["REVOPS_RAW.SOURCES"]
        S1[(sf_accounts)]
        S2[(sf_opportunities)]
        S3[(stripe_invoices)]
        S4[(product_events)]
    end

    subgraph Staging ["Staging (Views)"]
        STG1[stg_sf__accounts]
        STG2[stg_sf__opportunities]
        STG3[stg_stripe__invoices]
        STG4[stg_products__events]
    end

    subgraph Intermediate ["Intermediate (Views)"]
        INT1[int_account_mapping]
        INT2[int_accounts__deduplicated]
        INT3[int_invoices__account_matched]
    end

    subgraph Marts ["Marts (Tables)"]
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

## Mart Models

| Model | Grain | Notes |
| :--- | :--- | :--- |
| `dim_accounts` | 1 row per deduplicated account | Keeps earliest `created_at` per `website_domain`; calculates `account_tenure_days`. |
| `fct_opportunities` | 1 row per opportunity | Remaps to `master_account_id`; calculates `net_arr_amount` after `discount_pct`. |
| `fct_invoices` | 1 row per invoice | Links to `dim_accounts` via CRM ID or fallback domain match; flags `is_paid`. |
| `fct_product_usage` | 1 row per product event | Parses JSON metadata (`duration_ms`, `is_admin`, `source_app`) and maps to `master_account_id`. |
| `account_health` | 1 row per account | Rolls up ARR, paid revenue, past-due balance, and 30-day usage recency into `account_health_status`. |

### Account Health Rules (`account_health_status`)
* **`At Risk - Billing`**: `past_due_amount > 0`
* **`At Risk - Low Usage`**: `last_active_at` is null or older than 30 days
* **`Healthy`**: Active within 30 days with no past-due balance

## Data Tests
* **Freshness (`_sources.yml`):** `sf_opportunities` warns after 24h and errors after 48h on `UPDATED_AT`.
* **Keys & Referential Integrity (`_marts__models.yml`):** `unique` and `not_null` on all primary keys, plus `relationships` checks ensuring `fct_opportunities.account_id` and `fct_invoices.account_id` resolve to `dim_accounts.account_id`.
* **Accepted Values:** `account_health_status` is constrained to `['Healthy', 'At Risk - Low Usage', 'At Risk - Billing']`.

## Running the Project
Developed in **dbt Cloud** connected to **Snowflake** (`default` profile):

```bash
dbt source freshness
dbt build
```