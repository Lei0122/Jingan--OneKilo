-- 平台 SQL 内容，参数由平台绑定
select jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(r) order by r.start_at,r.session_id),'[]'::jsonb)) from (
select event_id::text as event_id, session_id::text as session_id, venue_id::text as venue_id,venue_name,event_name,category,
to_char(start_at,'YYYY-MM-DD HH24:MI') as start_at,to_char(end_at,'YYYY-MM-DD HH24:MI') as end_at,capacity,booked
from ja_v1.ja_my_listing
where visible and start_at >= (payload::jsonb->>'from_at')::timestamp and start_at < (payload::jsonb->>'until_at')::timestamp
and (coalesce(length(payload::jsonb->>'venue'),0)=0 or venue_id::text=payload::jsonb->>'venue')
and (coalesce(length(payload::jsonb->>'category'),0)=0 or category=payload::jsonb->>'category')
and (coalesce(length(payload::jsonb->>'kw'),0)=0 or position(lower(payload::jsonb->>'kw') in lower(event_name))>0)
) r
