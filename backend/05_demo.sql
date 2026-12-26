-- 单独选择 A/B/C 执行。仅供授权演示测试库，102 是手册中用户甲的样例业务编号。
-- A：会前与保存后各查一次，对比新增 trip_id，确认 stop_no 及 402 → 406。
SELECT t.trip_id,i.stop_no,i.session_id,a.event_name,a.start_at,a.end_at
FROM ja_v1.ja_trip t
JOIN ja_v1.ja_trip_item i ON i.trip_id=t.trip_id
LEFT JOIN ja_v1.ja_public a ON a.session_id=i.session_id
WHERE t.visitor_id=102
ORDER BY t.trip_id DESC,i.stop_no;

-- B：此处只替换一次 -1 为已确认的本次编号（不带千位逗号）。
-- 未替换时不返回行，不能把空结果当作删除成功。
WITH target AS (SELECT CAST(-1 AS bigint) AS id)
SELECT x.id AS trip_id,
 (SELECT COUNT(*) FROM ja_v1.ja_trip t WHERE t.trip_id=x.id) AS trip_count,
 (SELECT COUNT(*) FROM ja_v1.ja_trip_item i WHERE i.trip_id=x.id) AS item_count
FROM target x WHERE x.id>0;

-- C：结构讲解时展示公共视图与模糊匹配。
SELECT event_id,event_name,session_id,start_at
FROM ja_v1.ja_public WHERE event_name LIKE '%街角%' ORDER BY start_at;
