with invoices as (
    select * from {{ ref('stg_stripe__invoices') }}
),

account_mapping as (
    select * from {{ ref('int_account_mapping') }}
),

deduplicated_accounts as (
    select * from {{ ref('int_accounts__deduplicated') }}
),

matched_invoices as (
    select
        invoices.invoice_id,
        coalesce(
            account_mapping.master_account_id,
            deduplicated_accounts.account_id
        ) as resolved_account_id,
        case
            when invoices.crm_account_id is null
                and deduplicated_accounts.account_id is not null
                then true
            else false
        end as is_domain_matched,
        invoices.customer_domain,
        invoices.invoice_date,
        invoices.amount_billed,
        invoices.invoice_status
    from invoices
    left join account_mapping
        on invoices.crm_account_id = account_mapping.account_id
    left join deduplicated_accounts
        on invoices.customer_domain = deduplicated_accounts.website_domain

)

select * from matched_invoices