with accounts as (
    select * from {{ ref('int_accounts__deduplicated') }}
),

final as (
    select
        account_id,
        account_name,
        website_domain,
        industry,
        employee_count,
        account_tier,
        created_at as account_created_at,
        datediff('day', created_at, current_timestamp()) as account_tenure_days
    from accounts
)

select * from final
