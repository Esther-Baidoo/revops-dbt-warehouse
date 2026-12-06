with renamed_account as (

select
    account_id,
    trim(account_name) as account_name,
    lower(trim(website_domain)) as website_domain,
    coalesce(industry, 'Unknown') as industry,
    employee_count::integer as employee_count,
    account_tier,
    created_at::timestamp_ntz as created_at
from {{ source('revops_raw', 'sf_accounts') }}
)

select * from renamed_account