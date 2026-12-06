with account_mapping as (
    select 
        account_id,
        first_value(account_id) over (partition by coalesce(website_domain, account_id) order by created_at asc, account_id asc
        ) as master_account_id
    from {{ ref('stg_sf__accounts') }}
)

select * from account_mapping