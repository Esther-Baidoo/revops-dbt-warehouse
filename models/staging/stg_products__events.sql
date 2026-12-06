with renamed_event as (

select
    raw_json:event_id::string as event_id,
    raw_json:event_timestamp::timestamp_ntz as event_timestamp,
    raw_json:account_id::string as account_id,
    lower(raw_json:user_email::string) as user_email,
    raw_json:event_type::string as event_type,
    raw_json:metadata:duration_ms::integer as duration_ms,
    raw_json:metadata:is_admin::boolean as is_admin,
    raw_json:metadata:source_app::string as source_app,
    round(raw_json:metadata:duration_ms::integer / 1000.0, 2) as duration_seconds
from {{ source('revops_raw', 'product_events') }}
)

select * from renamed_event