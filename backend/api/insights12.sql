-- KES Plus POST /walk/insights12，仅粘贴到平台匿名块编辑器
DECLARE
request_body_ json := :requestBody;
result_ JSONB;
j jsonb := (request_body_->>'payload')::jsonb;
BEGIN
result_ := json_build_object('data',(select jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(r) order by r.start_at,r.session_id),'[]'::jsonb)) from (
select event_id::text as event_id, session_id::text as session_id, venue_id::text as venue_id,venue_name,event_name,category,
to_char(start_at,'YYYY-MM-DD HH24:MI') as start_at,to_char(end_at,'YYYY-MM-DD HH24:MI') as end_at,capacity,booked
from ja_v1.ja_my_listing
where visible and start_at >= (j->>'from_at')::timestamp and start_at < (j->>'until_at')::timestamp
and (coalesce(length(j->>'venue'),0)=0 or venue_id::text=j->>'venue')
and (coalesce(length(j->>'category'),0)=0 or category=j->>'category')
and (coalesce(length(j->>'kw'),0)=0 or position(lower(j->>'kw') in lower(event_name))>0)
) r));
:response_ := result_;
END;
