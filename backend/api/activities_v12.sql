-- KES Plus POST /walk/activities_v12，仅粘贴到平台匿名块编辑器
DECLARE
    request_body_ json := :requestBody;
    response_ jsonb;
    
    result_ JSON;
    required_params_ text[];
BEGIN
    
    IF ARRAY_LENGTH(required_params_, 1) IS NOT NULL THEN
        "kesplus_platform"."exception"("kesplus_platform"."exception".TYPE_PLATFORM, "kesplus_platform".error_code.MISS_REQUIRED_PARAM, array[required_params_::text]);
    END IF;
    select jsonb_build_object('data', row_to_json(t)) INTO result_ from (select jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(t) order by t.session_id),'[]'::jsonb)) as result from ja_v1.ja_my_listing t) t;
    
    :response_ := result_;
END;
