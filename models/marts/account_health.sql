with accounts as (
    select * from {{ ref('dim_accounts') }}
),

opp_metrics as (
    select
        account_id,
        count(*) as total_opportunities,
        count_if(is_closed_won) as won_opportunities,
        coalesce(sum(case when is_closed_won then net_arr_amount else 0 end), 0) as total_won_arr
    from {{ ref('fct_opportunities') }}
    group by 1
),

invoice_metrics as (
    select
        account_id,
        count(*) as total_invoices,
        coalesce(sum(case when is_paid then amount_billed else 0 end), 0) as total_paid_revenue,
        coalesce(sum(case when invoice_status = 'past_due' then amount_billed else 0 end), 0) as past_due_amount
    from {{ ref('fct_invoices') }}
    group by 1
),

usage_metrics as (
    select
        account_id,
        count(*) as total_events,
        count(distinct user_email) as active_users,
        max(event_timestamp) as last_active_at
    from {{ ref('fct_product_usage') }}
    group by 1
),

final as (
    select
        accounts.account_id,
        accounts.account_name,
        accounts.website_domain,
        accounts.industry,
        accounts.account_tier,
        accounts.account_tenure_days,
        coalesce(opp_metrics.total_opportunities, 0) as total_opportunities,
        coalesce(opp_metrics.won_opportunities, 0) as won_opportunities,
        coalesce(opp_metrics.total_won_arr, 0) as total_won_arr,
        coalesce(invoice_metrics.total_invoices, 0) as total_invoices,
        coalesce(invoice_metrics.total_paid_revenue, 0) as total_paid_revenue,
        coalesce(invoice_metrics.past_due_amount, 0) as past_due_amount,
        coalesce(usage_metrics.total_events, 0) as total_events,
        coalesce(usage_metrics.active_users, 0) as active_users,
        usage_metrics.last_active_at,
        case
            when coalesce(invoice_metrics.past_due_amount, 0) > 0 then 'At Risk - Billing'
            when usage_metrics.last_active_at is null
                or datediff('day', usage_metrics.last_active_at, current_timestamp()) > 30 then 'At Risk - Low Usage'
            else 'Healthy'
        end as account_health_status
    from accounts
    left join opp_metrics on accounts.account_id = opp_metrics.account_id
    left join invoice_metrics on accounts.account_id = invoice_metrics.account_id
    left join usage_metrics on accounts.account_id = usage_metrics.account_id

)

select * from final