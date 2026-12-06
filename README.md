# revops_warehouse

A dbt + Snowflake data warehouse modeling B2B SaaS CRM, billing, and product usage data into a star schema for revenue reporting and account health tracking.

## Business Problem
In B2B SaaS, Sales, Finance, and Product teams often report conflicting numbers because customer data lives in disconnected systems:
* **Duplicate CRM accounts** split a single customer's pipeline and revenue across multiple Salesforce records.
* **Self-serve Stripe invoices** often lack a Salesforce Account ID, leaving paid revenue unattributed to accounts.
* **Raw product usage logs** sit in nested JSON, making it hard for Customer Success to spot inactive accounts before renewal.

This project resolves those identities into a single `dim_accounts` dimension and combines pipeline, billing, and usage into an `account_health` mart so GTM teams can track net ARR and flag churn risk early.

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