-- 平台 SQL 内容，参数由平台绑定
select jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(t) order by t.session_id),'[]'::jsonb)) as result from ja_v1.ja_my_listing t
