-- 用建库角色只读检查。未增加活动时应分别得到 7、7、14、5。
SELECT (SELECT count(*) FROM ja_v1.ja_venue) venues,
 (SELECT count(*) FROM ja_v1.ja_event) events,
 (SELECT count(*) FROM ja_v1.ja_public) sessions,
 (SELECT count(*) FROM ja_v1.ja_event_image) photos;
SELECT count(*) AS unbound FROM ja_v1.ja_user WHERE platform_key LIKE 'UNBOUND%';
SELECT * FROM ja_v1.ja_conflicts('401,402');
SELECT * FROM ja_v1.ja_conflicts('402,406');
