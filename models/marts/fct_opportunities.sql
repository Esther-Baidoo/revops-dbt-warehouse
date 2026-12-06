with opportunities as (
    select * from {{ ref('stg_sf__opportunities') }}
),

account_mapping as (
    select * from {{ ref('int_account_mapping') }}
),

final as (
    select
        o.opportunity_id,
        coalesce(a.master_account_id, o.account_id) as account_id,
        o.opportunity_name,
        o.stage_name,
        o.amount as gross_amount,
        o.discount_pct,
        round(o.amount * (1 - coalesce(o.discount_pct, 0) / 100.0), 2
        )::number(18, 2) as net_arr_amount,
        o.stage_name = 'Closed Won' as is_closed_won,
        o.had_negative_amount_flag,
        o.close_date,
        o.updated_at
    from opportunities as o
    left join account_mapping as a
        on o.account_id = a.account_id
)

select * from final