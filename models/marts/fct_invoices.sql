with matched_invoices as (
    select * from {{ ref('int_invoices__account_matched') }}
),

final as (
    select
        invoice_id,
        resolved_account_id as account_id,
        customer_domain,
        invoice_date,
        amount_billed,
        invoice_status,
        invoice_status = 'paid' as is_paid,
        is_domain_matched
    from matched_invoices
)

select * from final
