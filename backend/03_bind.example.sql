-- 复制为 03_bind.local.sql，替换全部尖括号占位符后仅在新实例运行。
BEGIN;
UPDATE ja_v1.ja_user SET platform_key='<MERCHANT_A_ID>' WHERE user_id=101;
UPDATE ja_v1.ja_user SET platform_key='<VISITOR_A_ID>' WHERE user_id=102;
UPDATE ja_v1.ja_user SET platform_key='<MERCHANT_B_ID>' WHERE user_id=103;
UPDATE ja_v1.ja_user SET platform_key='<VISITOR_B_ID>' WHERE user_id=104;
GRANT USAGE ON SCHEMA ja_v1 TO "<VISITOR_ROLE>", "<MERCHANT_ROLE>";
GRANT SELECT ON ja_v1.ja_me12,ja_v1.ja_my_listing,ja_v1.ja_public TO "<VISITOR_ROLE>", "<MERCHANT_ROLE>";
GRANT USAGE ON SEQUENCE ja_v1.ja_new_id TO "<VISITOR_ROLE>", "<MERCHANT_ROLE>";
GRANT SELECT,INSERT(session_id,user_id),UPDATE(cancelled_at,reserved_at) ON ja_v1.ja_mine12 TO "<VISITOR_ROLE>";
GRANT SELECT,INSERT,DELETE ON ja_v1.ja_my_trips12,ja_v1.ja_my_stops12 TO "<VISITOR_ROLE>";
GRANT EXECUTE ON FUNCTION ja_v1.ja_route_live(text),ja_v1.ja_ids(text),ja_v1.ja_reserve_live(text) TO "<VISITOR_ROLE>";
GRANT SELECT,INSERT,UPDATE ON ja_v1.ja_places12,ja_v1.ja_events12,ja_v1.ja_slots12 TO "<MERCHANT_ROLE>";
GRANT SELECT,INSERT,DELETE,UPDATE(sort_order) ON ja_v1.ja_pictures12 TO "<MERCHANT_ROLE>";
GRANT EXECUTE ON FUNCTION ja_v1.ja_shop_live(text) TO "<MERCHANT_ROLE>";
COMMIT;
