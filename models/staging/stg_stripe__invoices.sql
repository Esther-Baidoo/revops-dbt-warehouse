with renamed_invoice as (

    select
        invoice_id,
        crm_account_id,
        lower(trim(customer_domain)) as customer_domain,
        invoice_date::date as invoice_date,
        amount_billed::number(18, 2) as amount_billed,
        lower(trim(status)) as invoice_status
    from {{ source('revops_raw', 'stripe_invoices') }}
)

select * from renamed_invoice