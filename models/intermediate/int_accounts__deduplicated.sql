with deduplicated_accounts as (
    select 
            account_id,
            account_name,
            website_domain, 
            industry,
            employee_count,
            account_tier,
            created_at
    from {{ ref('stg_sf__accounts') }}
    qualify row_number() over(partition by coalesce(website_domain, account_id) order by created_at asc, account_id asc) = 1
)

select * from deduplicated_accounts