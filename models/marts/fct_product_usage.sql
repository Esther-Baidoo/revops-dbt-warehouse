with events as (
    select * from {{ ref('stg_products__events') }}
),

account_mapping as (
    select * from {{ ref('int_account_mapping') }}
),

final as (
    select
        events.event_id,
        coalesce(account_mapping.master_account_id, events.account_id) as account_id,
        events.user_email,
        events.event_type,
        events.event_timestamp,
        date_trunc('month', events.event_timestamp)::date as activity_month,
        events.duration_ms,
        events.is_admin,
        events.source_app
    from events
    left join account_mapping
        on events.account_id = account_mapping.account_id
)

select * from final
