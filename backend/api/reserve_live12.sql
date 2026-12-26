-- KES Plus POST /walk/reserve_live12，仅粘贴到平台匿名块编辑器
DECLARE
request_body_ json := :requestBody;
result_ JSONB;
BEGIN
result_ := json_build_object('data',ja_v1.ja_reserve_live(request_body_->>'payload'));
:response_ := result_;
END;
