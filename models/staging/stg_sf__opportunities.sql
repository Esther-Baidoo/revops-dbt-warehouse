with renamed_opp as (
select
    opportunity_id,
    account_id,
    trim(opportunity_name) as opportunity_name,
    stage_name,
    abs(amount)::number(18, 2) as amount, 
    case when amount < 0 then true else false end as had_negative_amount_flag,
    discount_pct::number(5, 2) as discount_pct,
    close_date::date as close_date,
    updated_at::timestamp_ntz as updated_at
from {{ source('revops_raw', 'sf_opportunities') }}
)

select * from renamed_opp