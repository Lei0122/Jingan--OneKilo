--
-- Kingbase database dump
--

-- Dumped from database version 12.1
-- Dumped by sys_dump version 12.1

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', 'public', false);
SET exclude_reserved_words = '';
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;
SET default_with_oids = off;
SET default_with_rowid = off;

--
-- Name: ja_v1; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA ja_v1;


--
-- Name: ja_actor(text, text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_actor(k text, required_role text) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint;
BEGIN
 SELECT user_id INTO uid FROM ja_user WHERE platform_key=k AND role_code=required_role;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
 RETURN uid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_book(text, bigint, boolean); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_book(k text, sid bigint, reserve boolean) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
declare actor_id bigint; cap integer;
begin
actor_id:=ja_actor(k,'visitor');
if actor_id is null or reserve is null then raise exception 'invalid visitor or action';end if;
perform 1 from ja_session where session_id=sid for update;
if not found then raise exception 'unknown session';end if;
if reserve then
select capacity into cap from ja_demo0_listing where session_id=sid and end_at>current_timestamp;
if coalesce(cap,0)<1 then raise exception 'booking unavailable';end if;
if not exists(select 1 from ja_booking where session_id=sid and visitor_id=actor_id) then
if (select count(*) from ja_booking where session_id=sid)>=cap then raise exception 'session full';end if;
insert into ja_booking(session_id,visitor_id) values(sid,actor_id);
end if;
else
delete from ja_booking where session_id=sid and visitor_id=actor_id;
end if;
return (select count(*) from ja_booking where session_id=sid);
end;
$KES_$;

/
\set SQLTERM ;


--
-- Name: ja_book12(text, bigint, boolean); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_book12(k text, sid bigint, adding boolean) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'visitor'); cap integer; active boolean; eid bigint;
BEGIN
 SELECT event_id INTO eid FROM ja_session WHERE session_id=sid;
 PERFORM 1 FROM ja_event WHERE event_id=eid FOR UPDATE;
 PERFORM 1 FROM ja_session WHERE session_id=sid FOR UPDATE;
 SELECT capacity,visible INTO cap,active FROM ja_catalog WHERE session_id=sid;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_SESSION'; END IF;
 IF adding THEN
  IF NOT active OR cap IS NULL THEN RAISE EXCEPTION 'JA_CLOSED'; END IF;
  IF EXISTS(SELECT 1 FROM ja_reservation WHERE session_id=sid AND user_id=uid AND cancelled_at IS NULL) THEN RETURN sid; END IF;
  IF (SELECT count(*) FROM ja_reservation WHERE session_id=sid AND cancelled_at IS NULL)>=cap THEN RAISE EXCEPTION 'JA_FULL'; END IF;
  UPDATE ja_reservation SET cancelled_at=NULL,reserved_at=current_timestamp WHERE session_id=sid AND user_id=uid;
  IF NOT FOUND THEN INSERT INTO ja_reservation(session_id,user_id) VALUES(sid,uid); END IF;
 ELSE
  UPDATE ja_reservation SET cancelled_at=current_timestamp WHERE session_id=sid AND user_id=uid AND cancelled_at IS NULL;
 END IF;
 RETURN sid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_change12(text, bigint, bigint, text, timestamp without time zone, timestamp without time zone); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_change12(k text, eid bigint, sid bigint, op text, a timestamp without time zone, b timestamp without time zone) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
BEGIN
 PERFORM ja_lock_event(k,eid);
 IF op='add' AND EXISTS(SELECT 1 FROM ja_session WHERE event_id=eid AND capacity IS NOT NULL) THEN RAISE EXCEPTION 'JA_USE_EDIT'; END IF;
 IF EXISTS(SELECT 1 FROM ja_catalog WHERE event_id=eid AND session_id=sid AND reserved_count>0) THEN RAISE EXCEPTION 'JA_BOOKED'; END IF;
 RETURN ja_session_change(k,eid,sid,op,a,b);
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_checked_ids(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_checked_ids(raw_ids text) RETURNS bigint[]
    LANGUAGE plpgsql STABLE
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE ids bigint[]:=ja_ids(raw_ids); n integer; days integer;
BEGIN
 SELECT count(*),count(DISTINCT date_trunc('day',start_at)) INTO n,days FROM ja_session WHERE session_id=ANY(ids);
 IF n<>cardinality(ids) THEN RAISE EXCEPTION 'JA_MISSING'; END IF;
 IF days<>1 THEN RAISE EXCEPTION 'JA_DAY'; END IF;
 RETURN ids;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_conflicts(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_conflicts(raw_ids text) RETURNS TABLE(a_id bigint, a_name varchar, a_start timestamp without time zone, a_end timestamp without time zone, b_id bigint, b_name varchar, b_start timestamp without time zone, b_end timestamp without time zone)
    LANGUAGE plpgsql STABLE
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE ids bigint[]:=ja_checked_ids(raw_ids);
BEGIN
 RETURN QUERY SELECT a.session_id,a.event_name,a.start_at,a.end_at,
 b.session_id,b.event_name,b.start_at,b.end_at
 FROM ja_activity a JOIN ja_activity b ON a.session_id<b.session_id
 WHERE a.session_id=ANY(ids) AND b.session_id=ANY(ids)
 AND a.start_at<b.end_at AND b.start_at<a.end_at ORDER BY a.start_at,b.start_at,a.session_id,b.session_id;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_dispatch(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_dispatch(payload text) RETURNS jsonb
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE
 body jsonb:=payload::jsonb;
 action_name text:=body->>'action';
 params jsonb:=body->'params';
 actor_key text; actor_role text; result_rows jsonb;
BEGIN
 actor_key:=kesplus_platform."user"('userId');
 SELECT role_code INTO actor_role FROM ja_v1.ja_user WHERE platform_key=actor_key;
 IF actor_role IS NULL OR actor_key IN ('demo-visitor','demo-merchant','demo-merchant-b') THEN
  RAISE EXCEPTION 'JA_ROLE';
 END IF;
 IF jsonb_typeof(body) IS DISTINCT FROM 'object' OR jsonb_typeof(params) IS DISTINCT FROM 'object'
    OR (body - 'action' - 'params') <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
 CASE action_name
 WHEN 'identity' THEN
  IF params <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  result_rows:=jsonb_build_array(jsonb_build_object('role',actor_role));
 WHEN 'listing' THEN
  IF params <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(q) ORDER BY q.session_id),'[]'::jsonb) INTO result_rows FROM (
    SELECT a.*,exists(select 1 from ja_v1.ja_booking b where b.session_id=a.session_id and b.visitor_id=u.user_id) as mine
    FROM ja_v1.ja_demo0_listing a JOIN ja_v1.ja_venue v ON v.venue_id=a.venue_id
    JOIN ja_v1.ja_user u ON u.platform_key=actor_key
    WHERE actor_role='visitor' OR (actor_role='merchant' AND v.owner_id=u.user_id)
  ) q;
 WHEN 'booking' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'session_id' - 'reserve') <> '{}'::jsonb OR coalesce(params->>'session_id','') !~ '^[1-9][0-9]*$' OR jsonb_typeof(params->'reserve') IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  result_rows:=jsonb_build_array(jsonb_build_object('booked',ja_v1.ja_book(actor_key,(params->>'session_id')::bigint,(params->>'reserve')::boolean)));
 WHEN 'map' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'from_at' - 'until_at' - 'category' - 'pattern') <> '{}'::jsonb OR NOT (params ? 'from_at') OR NOT (params ? 'until_at') OR NOT (params ? 'category') OR NOT (params ? 'pattern') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT * FROM ja_v1.ja_activity
WHERE start_at>=CAST((params->>'from_at') AS timestamp) AND start_at<CAST((params->>'until_at') AS timestamp)
 AND (CAST((params->>'category') AS text) IS NULL OR category=CAST((params->>'category') AS text))
 AND (CAST((params->>'pattern') AS text) IS NULL OR event_name LIKE CAST((params->>'pattern') AS text) ESCAPE '!')
ORDER BY start_at,session_id
) q ORDER BY q.start_at,q.session_id
  ) AS row_data;
 WHEN 'detail' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT * FROM ja_v1.ja_activity WHERE event_id=CAST((params->>'event_id') AS bigint) ORDER BY start_at,session_id
) q ORDER BY q.start_at,q.session_id
  ) AS row_data;
 WHEN 'candidates' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'day') <> '{}'::jsonb OR NOT (params ? 'day') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT * FROM ja_v1.ja_activity WHERE start_at>=date_trunc('day',CAST((params->>'day') AS timestamp))
 AND start_at<date_trunc('day',CAST((params->>'day') AS timestamp))+interval '1 day' ORDER BY start_at,session_id
) q ORDER BY q.start_at,q.session_id
  ) AS row_data;
 WHEN 'preview' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'ids') <> '{}'::jsonb OR NOT (params ? 'ids') OR (jsonb_typeof(params->'ids') <> 'string' OR (params->>'ids') !~ '^[1-9][0-9]*(,[1-9][0-9]*)*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT q.stop_no, CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT row_number() OVER(ORDER BY start_at,session_id) AS stop_no,a.*
FROM ja_v1.ja_activity a WHERE session_id=ANY(ja_v1.ja_checked_ids(CAST((params->>'ids') AS text))) ORDER BY stop_no
) q ORDER BY q.stop_no
  ) AS row_data;
 WHEN 'conflicts' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'ids') <> '{}'::jsonb OR NOT (params ? 'ids') OR (jsonb_typeof(params->'ids') <> 'string' OR (params->>'ids') !~ '^[1-9][0-9]*(,[1-9][0-9]*)*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.a_id AS varchar(20)) AS a_id, q.a_name, to_char(q.a_start,'YYYY-MM-DD HH24:MI:SS') AS a_start, to_char(q.a_end,'YYYY-MM-DD HH24:MI:SS') AS a_end, CAST(q.b_id AS varchar(20)) AS b_id, q.b_name, to_char(q.b_start,'YYYY-MM-DD HH24:MI:SS') AS b_start, to_char(q.b_end,'YYYY-MM-DD HH24:MI:SS') AS b_end FROM (
SELECT * FROM ja_v1.ja_conflicts(CAST((params->>'ids') AS text))
) q ORDER BY q.a_start,q.b_start
  ) AS row_data;
 WHEN 'save' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'ids') <> '{}'::jsonb OR NOT (params ? 'ids') OR (jsonb_typeof(params->'ids') <> 'string' OR (params->>'ids') !~ '^[1-9][0-9]*(,[1-9][0-9]*)*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id FROM (
SELECT ja_v1.ja_trip_save(CAST(actor_key AS text),CAST((params->>'ids') AS text)) AS trip_id
) q
  ) AS row_data;
 WHEN 'history' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id, to_char(q.trip_date,'YYYY-MM-DD') AS trip_date, q.stops FROM (
SELECT t.trip_id,t.trip_date,count(*) AS stops FROM ja_v1.ja_trip t JOIN ja_v1.ja_trip_item i ON i.trip_id=t.trip_id
WHERE t.visitor_id=ja_v1.ja_actor(CAST(actor_key AS text),'visitor')
GROUP BY t.trip_id,t.trip_date ORDER BY t.trip_date DESC,t.trip_id DESC
) q ORDER BY q.trip_date DESC,q.trip_id DESC
  ) AS row_data;
 WHEN 'reopen' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'trip_id') <> '{}'::jsonb OR NOT (params ? 'trip_id') OR (jsonb_typeof(params->'trip_id') <> 'string' OR (params->>'trip_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id, to_char(q.trip_date,'YYYY-MM-DD') AS trip_date, q.stop_no, CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT t.trip_id,t.trip_date,i.stop_no,a.* FROM ja_v1.ja_trip t JOIN ja_v1.ja_trip_item i ON t.trip_id=i.trip_id
JOIN ja_v1.ja_activity a ON a.session_id=i.session_id
WHERE t.trip_id=CAST((params->>'trip_id') AS bigint) AND t.visitor_id=ja_v1.ja_actor(CAST(actor_key AS text),'visitor') ORDER BY i.stop_no
) q ORDER BY q.stop_no
  ) AS row_data;
 WHEN 'removeTrip' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'trip_id') <> '{}'::jsonb OR NOT (params ? 'trip_id') OR (jsonb_typeof(params->'trip_id') <> 'string' OR (params->>'trip_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id FROM (
SELECT ja_v1.ja_trip_delete(CAST(actor_key AS text),CAST((params->>'trip_id') AS bigint)) AS trip_id
) q
  ) AS row_data;
 WHEN 'venue' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'venue_id' - 'venue_name' - 'address_text' - 'map_x' - 'map_y') <> '{}'::jsonb OR NOT (params ? 'venue_id') OR (params->>'venue_id' IS NOT NULL AND (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$')) OR NOT (params ? 'venue_name') OR NOT (params ? 'address_text') OR NOT (params ? 'map_x') OR NOT (params ? 'map_y') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.venue_id AS varchar(20)) AS venue_id FROM (
SELECT ja_v1.ja_venue_put(CAST(actor_key AS text),CAST((params->>'venue_id') AS bigint),CAST((params->>'venue_name') AS text),CAST((params->>'address_text') AS text),CAST((params->>'map_x') AS integer),CAST((params->>'map_y') AS integer)) AS venue_id
) q
  ) AS row_data;
 WHEN 'removeVenue' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'venue_id') <> '{}'::jsonb OR NOT (params ? 'venue_id') OR (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.venue_id AS varchar(20)) AS venue_id FROM (
SELECT ja_v1.ja_venue_delete(CAST(actor_key AS text),CAST((params->>'venue_id') AS bigint)) AS venue_id
) q
  ) AS row_data;
 WHEN 'publish' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'venue_id' - 'event_name' - 'category' - 'description' - 'slots') <> '{}'::jsonb OR NOT (params ? 'venue_id') OR (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'event_name') OR NOT (params ? 'category') OR NOT (params ? 'description') OR NOT (params ? 'slots') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.event_id AS varchar(20)) AS event_id FROM (
SELECT ja_v1.ja_publish(CAST(actor_key AS text),CAST((params->>'venue_id') AS bigint),CAST((params->>'event_name') AS text),CAST((params->>'category') AS text),CAST((params->>'description') AS text),CAST((params->>'slots') AS text)) AS event_id
) q
  ) AS row_data;
 WHEN 'edit' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id' - 'venue_id' - 'event_name' - 'category' - 'description') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'venue_id') OR (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'event_name') OR NOT (params ? 'category') OR NOT (params ? 'description') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.event_id AS varchar(20)) AS event_id FROM (
SELECT ja_v1.ja_event_edit(CAST(actor_key AS text),CAST((params->>'event_id') AS bigint),CAST((params->>'venue_id') AS bigint),CAST((params->>'event_name') AS text),CAST((params->>'category') AS text),CAST((params->>'description') AS text)) AS event_id
) q
  ) AS row_data;
 WHEN 'session' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id' - 'session_id' - 'op' - 'start_at' - 'end_at') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'session_id') OR (NOT (params->>'op'='add' AND params->>'session_id' IS NULL) AND (jsonb_typeof(params->'session_id') <> 'string' OR (params->>'session_id') !~ '^[1-9][0-9]*$')) OR NOT (params ? 'op') OR NOT (params ? 'start_at') OR NOT (params ? 'end_at') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.session_id AS varchar(20)) AS session_id FROM (
SELECT ja_v1.ja_session_change(CAST(actor_key AS text),CAST((params->>'event_id') AS bigint),CAST((params->>'session_id') AS bigint),CAST((params->>'op') AS text),CAST((params->>'start_at') AS timestamp),CAST((params->>'end_at') AS timestamp)) AS session_id
) q
  ) AS row_data;
 WHEN 'removeEvent' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.event_id AS varchar(20)) AS event_id FROM (
SELECT ja_v1.ja_event_delete(CAST(actor_key AS text),CAST((params->>'event_id') AS bigint)) AS event_id
) q
  ) AS row_data;
 WHEN 'hours' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'day' - 'category' - 'pattern') <> '{}'::jsonb OR NOT (params ? 'day') OR NOT (params ? 'category') OR NOT (params ? 'pattern') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT q.hour_no, q.session_count FROM (
WITH windows AS (
 SELECT h AS hour_no,date_trunc('day',CAST((params->>'day') AS timestamp))+h*interval '1 hour' AS lo
 FROM generate_series(0,23) AS series(h)
)
SELECT w.hour_no,count(a.session_id) AS session_count FROM windows w LEFT JOIN ja_v1.ja_activity a
 ON a.start_at<w.lo+interval '1 hour' AND a.end_at>w.lo
 AND a.start_at>=date_trunc('day',CAST((params->>'day') AS timestamp))
 AND (CAST((params->>'category') AS text) IS NULL OR a.category=CAST((params->>'category') AS text))
 AND (CAST((params->>'pattern') AS text) IS NULL OR a.event_name LIKE CAST((params->>'pattern') AS text) ESCAPE '!')
GROUP BY w.hour_no ORDER BY w.hour_no
) q ORDER BY q.hour_no
  ) AS row_data;
 WHEN 'categories' THEN
  IF actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'from_at' - 'until_at') <> '{}'::jsonb OR NOT (params ? 'from_at') OR NOT (params ? 'until_at') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT q.category, q.session_count FROM (
SELECT category,count(*) AS session_count FROM ja_v1.ja_activity
WHERE start_at>=CAST((params->>'from_at') AS timestamp) AND start_at<CAST((params->>'until_at') AS timestamp)
GROUP BY category ORDER BY category
) q ORDER BY q.category
  ) AS row_data;
 WHEN 'picker' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.venue_id AS varchar(20)) AS venue_id, q.venue_name, q.address_text, q.map_x, q.map_y FROM (
SELECT v.venue_id,v.venue_name,v.address_text,v.map_x,v.map_y
FROM ja_v1.ja_venue v JOIN ja_v1.ja_user u ON u.user_id=v.owner_id
WHERE u.platform_key=CAST(actor_key AS text) AND u.role_code='merchant'
ORDER BY v.venue_id
) q ORDER BY q.venue_id
  ) AS row_data;
 WHEN 'merchant' THEN
  IF actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.event_id AS varchar(20)) AS event_id, q.event_name, q.category, q.description, CAST(q.venue_id AS varchar(20)) AS venue_id, q.venue_name, CAST(q.session_id AS varchar(20)) AS session_id, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT e.event_id,e.event_name,e.category,e.description,v.venue_id,v.venue_name,
       s.session_id,s.start_at,s.end_at
FROM ja_v1.ja_user u JOIN ja_v1.ja_venue v ON v.owner_id=u.user_id
JOIN ja_v1.ja_event e ON e.venue_id=v.venue_id
LEFT JOIN ja_v1.ja_session s ON s.event_id=e.event_id
WHERE u.platform_key=CAST(actor_key AS text) AND u.role_code='merchant'
ORDER BY e.event_id,s.start_at,s.session_id
) q ORDER BY q.event_id,q.start_at,q.session_id
  ) AS row_data;
 ELSE RAISE EXCEPTION 'JA_ACTION';
 END CASE;
 RETURN jsonb_build_object('rows',result_rows);
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_dispatch12(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_dispatch12(payload text) RETURNS jsonb
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE
 body jsonb:=payload::jsonb;
 action_name text:=body->>'action';
 params jsonb:=body->'params';
 actor_key text; actor_role text; result_rows jsonb;
BEGIN
 actor_key:=kesplus_platform."user"('userId');
 SELECT role_code INTO actor_role FROM ja_v1.ja_user WHERE platform_key=actor_key;
 IF actor_role IS NULL OR actor_key IN ('demo-visitor','demo-merchant','demo-merchant-b') THEN
  RAISE EXCEPTION 'JA_ROLE';
 END IF;
 IF jsonb_typeof(body) IS DISTINCT FROM 'object' OR jsonb_typeof(params) IS DISTINCT FROM 'object'
    OR (body - 'action' - 'params') <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
 CASE action_name
 WHEN 'map' THEN
  IF 'both' <> 'both' AND actor_role <> 'both' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'from_at' - 'until_at' - 'category' - 'pattern') <> '{}'::jsonb OR NOT (params ? 'from_at') OR NOT (params ? 'until_at') OR NOT (params ? 'category') OR NOT (params ? 'pattern') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT t.*,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reservation_required,c.reserved_count,c.capacity-c.reserved_count AS remaining,
 (v.owner_id=u.user_id) AS is_mine,EXISTS(SELECT 1 FROM ja_v1.ja_reservation b WHERE b.session_id=c.session_id AND b.user_id=u.user_id AND cancelled_at IS NULL) AS booked
 FROM (SELECT CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT * FROM ja_v1.ja_public
WHERE start_at>=CAST((params->>'from_at') AS timestamp) AND start_at<CAST((params->>'until_at') AS timestamp)
 AND (CAST((params->>'category') AS text) IS NULL OR category=CAST((params->>'category') AS text))
 AND (CAST((params->>'pattern') AS text) IS NULL OR event_name LIKE CAST((params->>'pattern') AS text) ESCAPE '!')
ORDER BY start_at,session_id
) q ORDER BY q.start_at,q.session_id) t JOIN ja_v1.ja_catalog c ON c.session_id=CAST(t.session_id AS bigint)
 JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id JOIN ja_v1.ja_user u ON u.platform_key=CAST(actor_key AS text) ORDER BY t.start_at,c.session_id
  ) AS row_data;
 WHEN 'detail' THEN
  IF 'both' <> 'both' AND actor_role <> 'both' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT t.*,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reservation_required,c.reserved_count,c.capacity-c.reserved_count AS remaining,
 (v.owner_id=u.user_id) AS is_mine,EXISTS(SELECT 1 FROM ja_v1.ja_reservation b WHERE b.session_id=c.session_id AND b.user_id=u.user_id AND cancelled_at IS NULL) AS booked
 FROM (SELECT CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT * FROM ja_v1.ja_public WHERE event_id=CAST((params->>'event_id') AS bigint) ORDER BY start_at,session_id
) q ORDER BY q.start_at,q.session_id) t JOIN ja_v1.ja_catalog c ON c.session_id=CAST(t.session_id AS bigint)
 JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id JOIN ja_v1.ja_user u ON u.platform_key=CAST(actor_key AS text) ORDER BY t.start_at,c.session_id
  ) AS row_data;
 WHEN 'candidates' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'day') <> '{}'::jsonb OR NOT (params ? 'day') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT t.*,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reservation_required,c.reserved_count,c.capacity-c.reserved_count AS remaining,
 (v.owner_id=u.user_id) AS is_mine,EXISTS(SELECT 1 FROM ja_v1.ja_reservation b WHERE b.session_id=c.session_id AND b.user_id=u.user_id AND cancelled_at IS NULL) AS booked
 FROM (SELECT CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT * FROM ja_v1.ja_public WHERE start_at>=date_trunc('day',CAST((params->>'day') AS timestamp))
 AND start_at<date_trunc('day',CAST((params->>'day') AS timestamp))+interval '1 day' ORDER BY start_at,session_id
) q ORDER BY q.start_at,q.session_id) t JOIN ja_v1.ja_catalog c ON c.session_id=CAST(t.session_id AS bigint)
 JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id JOIN ja_v1.ja_user u ON u.platform_key=CAST(actor_key AS text) ORDER BY t.start_at,c.session_id
  ) AS row_data;
 WHEN 'preview' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'ids') <> '{}'::jsonb OR NOT (params ? 'ids') OR (jsonb_typeof(params->'ids') <> 'string' OR (params->>'ids') !~ '^[1-9][0-9]*(,[1-9][0-9]*)*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT t.*,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reservation_required,c.reserved_count,c.capacity-c.reserved_count AS remaining,
 (v.owner_id=u.user_id) AS is_mine,EXISTS(SELECT 1 FROM ja_v1.ja_reservation b WHERE b.session_id=c.session_id AND b.user_id=u.user_id AND cancelled_at IS NULL) AS booked
 FROM (SELECT q.stop_no, CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT row_number() OVER(ORDER BY start_at,session_id) AS stop_no,a.*
FROM ja_v1.ja_activity a WHERE session_id=ANY(ja_v1.ja_checked_ids(CAST((params->>'ids') AS text))) ORDER BY stop_no
) q ORDER BY q.stop_no) t JOIN ja_v1.ja_catalog c ON c.session_id=CAST(t.session_id AS bigint)
 JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id JOIN ja_v1.ja_user u ON u.platform_key=CAST(actor_key AS text) ORDER BY t.stop_no
  ) AS row_data;
 WHEN 'conflicts' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'ids') <> '{}'::jsonb OR NOT (params ? 'ids') OR (jsonb_typeof(params->'ids') <> 'string' OR (params->>'ids') !~ '^[1-9][0-9]*(,[1-9][0-9]*)*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.a_id AS varchar(20)) AS a_id, q.a_name, to_char(q.a_start,'YYYY-MM-DD HH24:MI:SS') AS a_start, to_char(q.a_end,'YYYY-MM-DD HH24:MI:SS') AS a_end, CAST(q.b_id AS varchar(20)) AS b_id, q.b_name, to_char(q.b_start,'YYYY-MM-DD HH24:MI:SS') AS b_start, to_char(q.b_end,'YYYY-MM-DD HH24:MI:SS') AS b_end FROM (
SELECT * FROM ja_v1.ja_conflicts(CAST((params->>'ids') AS text))
) q ORDER BY q.a_start,q.b_start
  ) AS row_data;
 WHEN 'save' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'ids') <> '{}'::jsonb OR NOT (params ? 'ids') OR (jsonb_typeof(params->'ids') <> 'string' OR (params->>'ids') !~ '^[1-9][0-9]*(,[1-9][0-9]*)*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id FROM (
SELECT ja_v1.ja_trip_save(CAST(actor_key AS text),CAST((params->>'ids') AS text)) AS trip_id
) q
  ) AS row_data;
 WHEN 'history' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id, to_char(q.trip_date,'YYYY-MM-DD') AS trip_date, q.stops FROM (
SELECT t.trip_id,t.trip_date,count(*) AS stops FROM ja_v1.ja_trip t JOIN ja_v1.ja_trip_item i ON i.trip_id=t.trip_id
WHERE t.visitor_id=ja_v1.ja_actor(CAST(actor_key AS text),'visitor')
GROUP BY t.trip_id,t.trip_date ORDER BY t.trip_date DESC,t.trip_id DESC
) q ORDER BY q.trip_date DESC,q.trip_id DESC
  ) AS row_data;
 WHEN 'reopen' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'trip_id') <> '{}'::jsonb OR NOT (params ? 'trip_id') OR (jsonb_typeof(params->'trip_id') <> 'string' OR (params->>'trip_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT t.*,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reservation_required,c.reserved_count,c.capacity-c.reserved_count AS remaining,
 (v.owner_id=u.user_id) AS is_mine,EXISTS(SELECT 1 FROM ja_v1.ja_reservation b WHERE b.session_id=c.session_id AND b.user_id=u.user_id AND cancelled_at IS NULL) AS booked
 FROM (SELECT CAST(q.trip_id AS varchar(20)) AS trip_id, to_char(q.trip_date,'YYYY-MM-DD') AS trip_date, q.stop_no, CAST(q.session_id AS varchar(20)) AS session_id, CAST(q.event_id AS varchar(20)) AS event_id, CAST(q.venue_id AS varchar(20)) AS venue_id, q.event_name, q.category, q.description, q.venue_name, q.address_text, q.map_x, q.map_y, to_char(q.start_at,'YYYY-MM-DD HH24:MI:SS') AS start_at, to_char(q.end_at,'YYYY-MM-DD HH24:MI:SS') AS end_at FROM (
SELECT t.trip_id,t.trip_date,i.stop_no,a.* FROM ja_v1.ja_trip t JOIN ja_v1.ja_trip_item i ON t.trip_id=i.trip_id
JOIN ja_v1.ja_activity a ON a.session_id=i.session_id
WHERE t.trip_id=CAST((params->>'trip_id') AS bigint) AND t.visitor_id=ja_v1.ja_actor(CAST(actor_key AS text),'visitor') ORDER BY i.stop_no
) q ORDER BY q.stop_no) t JOIN ja_v1.ja_catalog c ON c.session_id=CAST(t.session_id AS bigint)
 JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id JOIN ja_v1.ja_user u ON u.platform_key=CAST(actor_key AS text) ORDER BY t.stop_no
  ) AS row_data;
 WHEN 'removeTrip' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'trip_id') <> '{}'::jsonb OR NOT (params ? 'trip_id') OR (jsonb_typeof(params->'trip_id') <> 'string' OR (params->>'trip_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.trip_id AS varchar(20)) AS trip_id FROM (
SELECT ja_v1.ja_trip_delete(CAST(actor_key AS text),CAST((params->>'trip_id') AS bigint)) AS trip_id
) q
  ) AS row_data;
 WHEN 'venue' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'venue_id' - 'venue_name' - 'address_text' - 'map_x' - 'map_y') <> '{}'::jsonb OR NOT (params ? 'venue_id') OR (params->>'venue_id' IS NOT NULL AND (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$')) OR NOT (params ? 'venue_name') OR NOT (params ? 'address_text') OR NOT (params ? 'map_x') OR NOT (params ? 'map_y') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.venue_id AS varchar(20)) AS venue_id FROM (
SELECT ja_v1.ja_venue_put(CAST(actor_key AS text),CAST((params->>'venue_id') AS bigint),CAST((params->>'venue_name') AS text),CAST((params->>'address_text') AS text),CAST((params->>'map_x') AS integer),CAST((params->>'map_y') AS integer)) AS venue_id
) q
  ) AS row_data;
 WHEN 'removeVenue' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'venue_id') <> '{}'::jsonb OR NOT (params ? 'venue_id') OR (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.venue_id AS varchar(20)) AS venue_id FROM (
SELECT ja_v1.ja_venue_delete(CAST(actor_key AS text),CAST((params->>'venue_id') AS bigint)) AS venue_id
) q
  ) AS row_data;
 WHEN 'publish' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'venue_id' - 'event_name' - 'category' - 'description' - 'content') <> '{}'::jsonb OR NOT (params ? 'venue_id') OR (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'event_name') OR NOT (params ? 'category') OR NOT (params ? 'description') OR NOT (params ? 'content') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(ja_v1.ja_write(actor_key,NULL,CAST((params->>'venue_id') AS bigint),(params->>'event_name'),(params->>'category'),(params->>'description'),(params->>'content')) AS text) event_id
  ) AS row_data;
 WHEN 'edit' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id' - 'venue_id' - 'event_name' - 'category' - 'description' - 'content') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'venue_id') OR (jsonb_typeof(params->'venue_id') <> 'string' OR (params->>'venue_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'event_name') OR NOT (params ? 'category') OR NOT (params ? 'description') OR NOT (params ? 'content') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(ja_v1.ja_write(actor_key,CAST((params->>'event_id') AS bigint),CAST((params->>'venue_id') AS bigint),(params->>'event_name'),(params->>'category'),(params->>'description'),(params->>'content')) AS text) event_id
  ) AS row_data;
 WHEN 'session' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id' - 'session_id' - 'op' - 'start_at' - 'end_at') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'session_id') OR (NOT (params->>'op'='add' AND params->>'session_id' IS NULL) AND (jsonb_typeof(params->'session_id') <> 'string' OR (params->>'session_id') !~ '^[1-9][0-9]*$')) OR NOT (params ? 'op') OR NOT (params ? 'start_at') OR NOT (params ? 'end_at') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.session_id AS varchar(20)) AS session_id FROM (
SELECT ja_v1.ja_change12(CAST(actor_key AS text),CAST((params->>'event_id') AS bigint),CAST((params->>'session_id') AS bigint),CAST((params->>'op') AS text),CAST((params->>'start_at') AS timestamp),CAST((params->>'end_at') AS timestamp)) AS session_id
) q
  ) AS row_data;
 WHEN 'removeEvent' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.event_id AS varchar(20)) AS event_id FROM (
SELECT ja_v1.ja_event_delete(CAST(actor_key AS text),CAST((params->>'event_id') AS bigint)) AS event_id
) q
  ) AS row_data;
 WHEN 'hours' THEN
  IF 'both' <> 'both' AND actor_role <> 'both' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'day' - 'category' - 'pattern') <> '{}'::jsonb OR NOT (params ? 'day') OR NOT (params ? 'category') OR NOT (params ? 'pattern') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT q.hour_no, q.session_count FROM (
WITH windows AS (
 SELECT h AS hour_no,date_trunc('day',CAST((params->>'day') AS timestamp))+h*interval '1 hour' AS lo
 FROM generate_series(0,23) AS series(h)
)
SELECT w.hour_no,count(a.session_id) AS session_count FROM windows w LEFT JOIN ja_v1.ja_public a
 ON a.start_at<w.lo+interval '1 hour' AND a.end_at>w.lo
 AND a.start_at>=date_trunc('day',CAST((params->>'day') AS timestamp))
 AND (CAST((params->>'category') AS text) IS NULL OR a.category=CAST((params->>'category') AS text))
 AND (CAST((params->>'pattern') AS text) IS NULL OR a.event_name LIKE CAST((params->>'pattern') AS text) ESCAPE '!')
GROUP BY w.hour_no ORDER BY w.hour_no
) q ORDER BY q.hour_no
  ) AS row_data;
 WHEN 'categories' THEN
  IF 'both' <> 'both' AND actor_role <> 'both' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'from_at' - 'until_at') <> '{}'::jsonb OR NOT (params ? 'from_at') OR NOT (params ? 'until_at') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT q.category, q.session_count FROM (
SELECT category,count(*) AS session_count FROM ja_v1.ja_public
WHERE start_at>=CAST((params->>'from_at') AS timestamp) AND start_at<CAST((params->>'until_at') AS timestamp)
GROUP BY category ORDER BY category
) q ORDER BY q.category
  ) AS row_data;
 WHEN 'picker' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(q.venue_id AS varchar(20)) AS venue_id, q.venue_name, q.address_text, q.map_x, q.map_y FROM (
SELECT v.venue_id,v.venue_name,v.address_text,v.map_x,v.map_y
FROM ja_v1.ja_venue v JOIN ja_v1.ja_user u ON u.user_id=v.owner_id
WHERE u.platform_key=CAST(actor_key AS text) AND u.role_code='merchant'
ORDER BY v.venue_id
) q ORDER BY q.venue_id
  ) AS row_data;
 WHEN 'merchant' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(c.event_id AS text) event_id,CAST(c.session_id AS text) session_id,CAST(c.venue_id AS text) venue_id,c.venue_name,c.address_text,c.map_x,c.map_y,c.event_name,c.category,c.description,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reserved_count,c.reservation_required,c.capacity-c.reserved_count remaining,to_char(c.start_at,'YYYY-MM-DD HH24:MI:SS') start_at,to_char(c.end_at,'YYYY-MM-DD HH24:MI:SS') end_at FROM ja_v1.ja_catalog c JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id WHERE v.owner_id=ja_v1.ja_actor(actor_key,'merchant') ORDER BY c.event_id,c.start_at
  ) AS row_data;
 WHEN 'reservationStats' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(c.event_id AS text) event_id,CAST(c.session_id AS text) session_id,CAST(c.venue_id AS text) venue_id,c.venue_name,c.address_text,c.map_x,c.map_y,c.event_name,c.category,c.description,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reserved_count,c.reservation_required,c.capacity-c.reserved_count remaining,to_char(c.start_at,'YYYY-MM-DD HH24:MI:SS') start_at,to_char(c.end_at,'YYYY-MM-DD HH24:MI:SS') end_at FROM ja_v1.ja_catalog c JOIN ja_v1.ja_venue v ON v.venue_id=c.venue_id WHERE v.owner_id=ja_v1.ja_actor(actor_key,'merchant') ORDER BY c.event_id,c.start_at
  ) AS row_data;
 WHEN 'myReservations' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params) <> '{}'::jsonb THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(c.event_id AS text) event_id,CAST(c.session_id AS text) session_id,CAST(c.venue_id AS text) venue_id,c.venue_name,c.address_text,c.map_x,c.map_y,c.event_name,c.category,c.description,c.summary,c.arrival_note,c.images,c.cover_mode,c.publish_status,c.session_status,c.visible,c.capacity,c.reserved_count,c.reservation_required,c.capacity-c.reserved_count remaining,to_char(c.start_at,'YYYY-MM-DD HH24:MI:SS') start_at,to_char(c.end_at,'YYYY-MM-DD HH24:MI:SS') end_at FROM ja_v1.ja_catalog c JOIN ja_v1.ja_reservation b ON b.session_id=c.session_id WHERE b.user_id=ja_v1.ja_actor(actor_key,'visitor') AND b.cancelled_at IS NULL ORDER BY c.start_at
  ) AS row_data;
 WHEN 'reserve' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'session_id') <> '{}'::jsonb OR NOT (params ? 'session_id') OR (jsonb_typeof(params->'session_id') <> 'string' OR (params->>'session_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(ja_v1.ja_book12(actor_key,CAST((params->>'session_id') AS bigint),true) AS text) session_id
  ) AS row_data;
 WHEN 'cancelReservation' THEN
  IF 'visitor' <> 'both' AND actor_role <> 'visitor' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'session_id') <> '{}'::jsonb OR NOT (params ? 'session_id') OR (jsonb_typeof(params->'session_id') <> 'string' OR (params->>'session_id') !~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(ja_v1.ja_book12(actor_key,CAST((params->>'session_id') AS bigint),false) AS text) session_id
  ) AS row_data;
 WHEN 'publishStatus' THEN
  IF 'merchant' <> 'both' AND actor_role <> 'merchant' THEN RAISE EXCEPTION 'JA_ROLE'; END IF;
  IF (params - 'event_id' - 'publish_status') <> '{}'::jsonb OR NOT (params ? 'event_id') OR (jsonb_typeof(params->'event_id') <> 'string' OR (params->>'event_id') !~ '^[1-9][0-9]*$') OR NOT (params ? 'publish_status') THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
  SELECT coalesce(jsonb_agg(row_data),'[]'::jsonb) INTO result_rows FROM (
SELECT CAST(ja_v1.ja_status(actor_key,CAST((params->>'event_id') AS bigint),(params->>'publish_status')) AS text) event_id
  ) AS row_data;
 ELSE RAISE EXCEPTION 'JA_ACTION';
 END CASE;
 RETURN jsonb_build_object('rows',result_rows);
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_event_delete(text, bigint); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_event_delete(k text, eid bigint) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
BEGIN
 PERFORM ja_lock_event(k,eid);
 PERFORM 1 FROM ja_session WHERE event_id=eid ORDER BY session_id FOR UPDATE;
 IF EXISTS(SELECT 1 FROM ja_trip_item i JOIN ja_session s ON i.session_id=s.session_id
  WHERE s.event_id=eid) THEN RAISE EXCEPTION 'JA_USED'; END IF;
 DELETE FROM ja_session WHERE event_id=eid;
 DELETE FROM ja_event WHERE event_id=eid;
 RETURN eid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_event_edit(text, bigint, bigint, text, text, text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_event_edit(k text, eid bigint, vid bigint, nm text, cat text, intro text) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
BEGIN
 PERFORM ja_lock_event(k,eid);
 PERFORM 1 FROM ja_venue WHERE venue_id=vid AND owner_id=ja_actor(k,'merchant') FOR KEY SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
 UPDATE ja_event SET event_name=trim(nm),venue_id=vid,category=cat,description=trim(intro)
 WHERE event_id=eid;
 RETURN eid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_ids(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_ids(raw_ids text) RETURNS bigint[]
    LANGUAGE plpgsql IMMUTABLE
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE ids bigint[];
BEGIN
 IF raw_ids IS NULL OR raw_ids='' THEN RAISE EXCEPTION 'JA_COUNT'; END IF;
 IF raw_ids !~ '^[0-9]+(,[0-9]+)*$' THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
 ids:=string_to_array(raw_ids,',')::bigint[];
 IF cardinality(ids) NOT BETWEEN 2 AND 4 THEN RAISE EXCEPTION 'JA_COUNT'; END IF;
 IF (SELECT count(DISTINCT id) FROM unnest(ids) AS t(id))<>cardinality(ids)
 THEN RAISE EXCEPTION 'JA_DUP'; END IF;
 RETURN ids;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_lock_event(text, bigint); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_lock_event(k text, eid bigint) RETURNS void
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'merchant');
BEGIN
 PERFORM 1 FROM ja_event e JOIN ja_venue v ON e.venue_id=v.venue_id
 WHERE e.event_id=eid AND v.owner_id=uid FOR UPDATE OF e;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_publish(text, bigint, text, text, text, text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_publish(k text, vid bigint, nm text, cat text, intro text, slots text) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'merchant'); eid bigint; j jsonb:=slots::jsonb; item jsonb;
BEGIN
 PERFORM 1 FROM ja_venue WHERE venue_id=vid AND owner_id=uid FOR KEY SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
 IF jsonb_typeof(j) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'JA_SLOTS'; END IF;
 IF jsonb_array_length(j)=0 THEN RAISE EXCEPTION 'JA_SLOTS'; END IF;
 eid:=nextval('ja_new_id');
 INSERT INTO ja_event(event_id,venue_id,event_name,category,description)
 VALUES(eid,vid,trim(nm),cat,trim(intro));
 FOR item IN SELECT value FROM jsonb_array_elements(j) LOOP
  INSERT INTO ja_session(session_id,event_id,start_at,end_at)
  VALUES(nextval('ja_new_id'),eid,(item->>'start_at')::timestamp,(item->>'end_at')::timestamp);
 END LOOP;
 RETURN eid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_reserve_live(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_reserve_live(payload text) RETURNS jsonb
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
declare sid bigint:=(payload::jsonb->>'session_id')::bigint; adding boolean:=(payload::jsonb->>'reserve')::boolean; uid bigint; r record;
begin
select user_id into uid from ja_me12 where role_code='visitor';
if uid is null or sid is null or adding is null then raise exception 'JA_ROLE'; end if;
perform pg_advisory_xact_lock(sid);
select * into r from ja_my_listing where session_id=sid;
if not found or r.capacity<=0 then raise exception 'JA_CLOSED';end if;
if adding and not r.mine then
 if r.booked>=r.capacity or r.end_at<=current_timestamp then raise exception 'JA_FULL_OR_ENDED';end if;
 update ja_mine12 set cancelled_at=null,reserved_at=current_timestamp where session_id=sid;
 if not found then insert into ja_mine12(session_id,user_id) values(sid,uid);end if;
elsif not adding then
 update ja_mine12 set cancelled_at=current_timestamp where session_id=sid and cancelled_at is null;
end if;
return (select jsonb_build_object('session_id',session_id,'mine',mine,'booked',booked) from ja_my_listing where session_id=sid);
end $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_route_live(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_route_live(payload text) RETURNS jsonb
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
declare uid bigint; a text:=payload::jsonb->>'action'; ids bigint[]; tid bigint; d timestamp; n int;
begin
select user_id into uid from ja_me12 where role_code='visitor';
if uid is null then raise exception 'JA_ROLE';end if;
if a='save' then
 ids:=ja_ids(payload::jsonb->>'ids');
 select count(*),min(start_at) into n,d from ja_my_listing where session_id=any(ids);
 if n is distinct from cardinality(ids) or n<2 or exists(select 1 from ja_my_listing where session_id=any(ids) and date_trunc('day',start_at)<>date_trunc('day',d)) then raise exception 'JA_INVALID';end if;
 if exists(select 1 from ja_my_listing x join ja_my_listing y on x.session_id<y.session_id and x.start_at<y.end_at and y.start_at<x.end_at where x.session_id=any(ids) and y.session_id=any(ids)) then raise exception 'JA_CONFLICT';end if;
 tid:=nextval('ja_new_id');
 insert into ja_my_trips12(trip_id,visitor_id,trip_date) values(tid,uid,date_trunc('day',d));
 insert into ja_my_stops12(trip_id,session_id,stop_no) select tid,session_id,row_number() over(order by start_at,session_id)::int from ja_my_listing where session_id=any(ids);
elsif a='remove' then
 tid:=(payload::jsonb->>'trip_id')::bigint;
 delete from ja_my_stops12 where trip_id=tid;
 delete from ja_my_trips12 where trip_id=tid;
 if not found then raise exception 'JA_MISSING';end if;
elsif a is distinct from 'history' then raise exception 'JA_ACTION';end if;
return (select jsonb_build_object('trips',coalesce(jsonb_agg(t order by t.trip_id desc),'[]'::jsonb)) from (select trip_id::text as trip_id,jsonb_agg(session_id::text order by stop_no) ids from ja_my_stops12 group by trip_id) t);
end $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_session_change(text, bigint, bigint, text, timestamp without time zone, timestamp without time zone); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_session_change(k text, eid bigint, sid bigint, op text, a timestamp without time zone, b timestamp without time zone) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
BEGIN
 PERFORM ja_lock_event(k,eid);
 IF op='add' AND sid IS NULL THEN
  sid:=nextval('ja_new_id');
  INSERT INTO ja_session(session_id,event_id,start_at,end_at) VALUES(sid,eid,a,b);
 ELSIF op IN ('edit','delete') THEN
  PERFORM 1 FROM ja_session WHERE session_id=sid AND event_id=eid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
  IF EXISTS(SELECT 1 FROM ja_trip_item WHERE session_id=sid) THEN RAISE EXCEPTION 'JA_USED'; END IF;
  IF op='edit' THEN
   UPDATE ja_session SET start_at=a,end_at=b WHERE session_id=sid;
  ELSE
   IF (SELECT count(*) FROM ja_session WHERE event_id=eid)<=1 THEN RAISE EXCEPTION 'JA_LAST'; END IF;
   DELETE FROM ja_session WHERE session_id=sid;
  END IF;
 ELSE RAISE EXCEPTION 'JA_ACTION';
 END IF;
 RETURN sid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_shop_live(text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_shop_live(payload text) RETURNS jsonb
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
declare pic jsonb; n int:=0; uri text;  j jsonb:=payload::jsonb; act text:=j->>'action'; uid bigint; vid bigint:=(j->>'venue_id')::bigint; eid bigint:=(j->>'event_id')::bigint; sid bigint; slot jsonb; x int; y int; a timestamp;b timestamp;cap int;st text; oldslot record; kept bigint[]:='{}';
begin
select user_id into uid from ja_me12 where role_code='merchant';
if uid is null then raise exception 'JA_ROLE';end if;
if act='places' then return (select jsonb_build_object('venues',coalesce(jsonb_agg(to_jsonb(p)-'owner_id'),'[]'::jsonb)) from ja_places12 p);end if;
if payload ~ '[<>]' then raise exception 'JA_TEXT';end if;
if act='venue' then
 x:=(j->>'map_x')::int;y:=(j->>'map_y')::int;
 if (x-500)^2+(y-350)^2>348^2 then raise exception 'JA_RADIUS';end if;
 if vid is null then
 vid:=nextval('ja_new_id');
 insert into ja_places12(venue_id,owner_id,venue_name,address_text,map_x,map_y) values(vid,uid,j->>'venue_name',j->>'address_text',x,y);
 else
 update ja_places12 set venue_name=j->>'venue_name',address_text=j->>'address_text',map_x=x,map_y=y where venue_id=vid;
 if not found then raise exception 'JA_OWNER';end if;
 end if;
 return jsonb_build_object('venue_id',vid);
end if;
if act is distinct from 'event' or not exists(select 1 from ja_places12 where venue_id=vid) then raise exception 'JA_OWNER';end if;
if coalesce(jsonb_array_length(j->'sessions'),0) not between 1 and 100 or coalesce(jsonb_array_length(j->'photos'),0)>4 then raise exception 'JA_INPUT';end if;
if eid is null then
 eid:=nextval('ja_new_id');
 insert into ja_events12(event_id,venue_id,event_name,description,category) values(eid,vid,j->>'event_name',j->>'description',j->>'category');
else
 perform 1 from ja_events12 where event_id=eid for update;
 if not found then raise exception 'JA_OWNER';end if;
 for sid in select session_id from ja_slots12 where event_id=eid order by session_id loop perform pg_advisory_xact_lock(sid);end loop;
 if exists(select 1 from ja_my_listing where event_id=eid and booked>0 and (venue_id<>vid or j->>'status'<>'published')) then raise exception 'JA_BOOKED';end if;
end if;
update ja_events12 set venue_id=vid,event_name=j->>'event_name',category=j->>'category',description=j->>'description',arrival_note=j->>'note',summary=j->>'summary',publish_status=j->>'status',updated_at=current_timestamp where event_id=eid;
for slot in select value from jsonb_array_elements(j->'sessions') loop
 sid:=(slot->>'session_id')::bigint;cap:=nullif((slot->>'limit')::int,0);a:=(slot->>'start_at')::timestamp;b:=(slot->>'end_at')::timestamp;
 st:=case when (slot->>'cancelled')::boolean then 'cancelled' else 'open' end;
 if sid is null then
 sid:=nextval('ja_new_id');
 insert into ja_slots12(session_id,event_id,start_at,end_at,capacity,session_status) values(sid,eid,a,b,cap,st);
 else
 select * into oldslot from ja_my_listing where session_id=sid and event_id=eid;
 if not found or sid=any(kept) then raise exception 'JA_OWNER';end if;
 if oldslot.booked>0 and (coalesce(cap,0)<oldslot.booked or a<>oldslot.start_at or b<>oldslot.end_at or st<>'open') then raise exception 'JA_BOOKED';end if;
 update ja_slots12 set start_at=a,end_at=b,capacity=cap,session_status=st where session_id=sid and event_id=eid;
 end if;
 kept:=array_append(kept,sid);
end loop;
if exists(select 1 from ja_my_listing where event_id=eid and not(session_id=any(kept)) and booked>0) then raise exception 'JA_BOOKED';end if;
update ja_slots12 set session_status='cancelled' where event_id=eid and not(session_id=any(kept));
if j->>'status'='published' and not exists(select 1 from ja_slots12 where event_id=eid and session_status='open') then raise exception 'JA_CLOSED';end if;
if j ? 'photos' then
 update ja_pictures12 set sort_order=null where event_id=eid;
 for pic in select value from jsonb_array_elements(j->'photos') loop
 n:=n+1;
 if pic ? 'key' then
 update ja_pictures12 set sort_order=n where event_id=eid and file_key=pic->>'key' and sort_order is null;
 if not found then raise exception 'JA_IMAGE_OWNER'; end if;
 else
 uri:=pic->>'src';
 if uri is null or length(uri)>1400000 or left(uri,23)<>'data:image/jpeg;base64,' or substr(uri,24) ~ '[^A-Za-z0-9+/=]' then raise exception 'JA_IMAGE';end if;
 if length(uri)<160 or mod(length(uri)-23,4)<>0 or substr(uri,24,4)<>'/9j/' or substr(uri,24) !~ '^[A-Za-z0-9+/]+(/Z|/9k=|/2Q==)$' then raise exception 'JA_IMAGE';end if;
 insert into ja_pictures12(file_key,owner_id,event_id,sort_order,photo) values('ja_'||nextval('ja_new_id')||'.jpg',uid,eid,n,uri);
 end if;
 end loop;
 delete from ja_pictures12 where event_id=eid and sort_order is null;
 update ja_events12 set cover_mode=case when n=0 or (j->>'auto')::boolean then 'auto' else 'upload' end where event_id=eid;
end if;
return jsonb_build_object('event_id',eid);
end $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_status(text, bigint, text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_status(k text, eid bigint, st text) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
BEGIN
 PERFORM ja_lock_event(k,eid);
 PERFORM 1 FROM ja_session WHERE event_id=eid ORDER BY session_id FOR UPDATE;
 IF st<>'published' AND EXISTS(SELECT 1 FROM ja_catalog WHERE event_id=eid AND reserved_count>0) THEN RAISE EXCEPTION 'JA_BOOKED'; END IF;
 IF st='published' AND NOT EXISTS(SELECT 1 FROM ja_session WHERE event_id=eid AND session_status='open') THEN RAISE EXCEPTION 'JA_SLOTS'; END IF;
 UPDATE ja_event SET publish_status=st,updated_at=current_timestamp WHERE event_id=eid;
 RETURN eid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_trip_delete(text, bigint); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_trip_delete(k text, tid bigint) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'visitor');
BEGIN
 PERFORM 1 FROM ja_trip WHERE trip_id=tid AND visitor_id=uid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
 DELETE FROM ja_trip_item WHERE trip_id=tid;
 DELETE FROM ja_trip WHERE trip_id=tid;
 RETURN tid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_trip_save(text, text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_trip_save(k text, raw_ids text) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'visitor'); ids bigint[]:=ja_ids(raw_ids); tid bigint; d date;
BEGIN
 -- 统一按主键锁场次,防止检查后改时或删除。检查不依赖前端预检结果。
 PERFORM 1 FROM ja_session WHERE session_id=ANY(ids) ORDER BY session_id FOR UPDATE;
 IF EXISTS(SELECT 1 FROM ja_conflicts(raw_ids)) THEN RAISE EXCEPTION 'JA_CONFLICT'; END IF;
 SELECT date_trunc('day',min(start_at)) INTO d FROM ja_session WHERE session_id=ANY(ids);
 tid:=nextval('ja_new_id');
 INSERT INTO ja_trip(trip_id,visitor_id,trip_date) VALUES(tid,uid,d);
 INSERT INTO ja_trip_item(trip_id,session_id,stop_no)
 SELECT tid,session_id,row_number() OVER(ORDER BY start_at,session_id)::integer
 FROM ja_session WHERE session_id=ANY(ids);
 IF (SELECT count(*) FROM ja_trip_item WHERE trip_id=tid)<>cardinality(ids)
 THEN RAISE EXCEPTION 'JA_INCOMPLETE'; END IF;
 RETURN tid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_venue_delete(text, bigint); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_venue_delete(k text, vid bigint) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'merchant');
BEGIN
 PERFORM 1 FROM ja_venue WHERE venue_id=vid AND owner_id=uid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
 IF EXISTS(SELECT 1 FROM ja_event WHERE venue_id=vid) THEN RAISE EXCEPTION 'JA_HAS_EVENTS'; END IF;
 DELETE FROM ja_venue WHERE venue_id=vid;
 RETURN vid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_venue_put(text, bigint, text, text, integer, integer); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_venue_put(k text, vid bigint, nm text, addr text, x integer, y integer) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE uid bigint:=ja_actor(k,'merchant');
BEGIN
 IF x IS NULL OR y IS NULL OR x NOT BETWEEN 0 AND 1000 OR y NOT BETWEEN 0 AND 700
 THEN RAISE EXCEPTION 'JA_MAP'; END IF;
 IF (x-500)^2+(y-350)^2>348^2 THEN RAISE EXCEPTION 'JA_MAP'; END IF;
 IF vid IS NULL THEN
  vid:=nextval('ja_new_id');
  INSERT INTO ja_venue(venue_id,owner_id,venue_name,address_text,map_x,map_y)
  VALUES(vid,uid,trim(nm),trim(addr),x,y);
 ELSE
  UPDATE ja_venue SET venue_name=trim(nm),address_text=trim(addr),map_x=x,map_y=y
   WHERE venue_id=vid AND owner_id=uid;
  IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
 END IF;
 RETURN vid;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_visible_trip(); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_visible_trip() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM ja_public WHERE session_id=NEW.session_id) THEN RAISE EXCEPTION 'JA_CLOSED'; END IF;
 RETURN NEW;
END $KES_$;

/
\set SQLTERM ;


--
-- Name: ja_write(text, bigint, bigint, text, text, text, text); Type: FUNCTION; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE FUNCTION ja_v1.ja_write(k text, eid bigint, vid bigint, nm text, cat text, intro text, content text) RETURNS bigint
    LANGUAGE plpgsql
    SET search_path TO 'ja_v1', 'pg_catalog', 'pg_temp'
    AS $KES_$
DECLARE j jsonb:=content::jsonb; x jsonb; sid bigint; n integer:=0; keep bigint[]:='{}'; cap integer; a timestamp; b timestamp; oldrow record; uid bigint:=ja_actor(k,'merchant');
BEGIN
 IF jsonb_typeof(j->'slots') IS DISTINCT FROM 'array' OR jsonb_typeof(j->'images') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'JA_FORMAT'; END IF;
 IF jsonb_array_length(j->'slots') NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'JA_SLOTS'; END IF;
 IF eid IS NULL THEN
  PERFORM 1 FROM ja_venue WHERE venue_id=vid AND owner_id=uid FOR KEY SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'JA_OWNER'; END IF;
  eid:=nextval('ja_new_id');
  INSERT INTO ja_event(event_id,venue_id,event_name,category,description) VALUES(eid,vid,nm,cat,intro);
 ELSE
  PERFORM ja_lock_event(k,eid);
  PERFORM 1 FROM ja_session WHERE event_id=eid ORDER BY session_id FOR UPDATE;
  IF EXISTS(SELECT 1 FROM ja_catalog WHERE event_id=eid AND venue_id<>vid AND reserved_count>0) THEN RAISE EXCEPTION 'JA_BOOKED'; END IF;
  PERFORM ja_event_edit(k,eid,vid,nm,cat,intro);
 END IF;
 UPDATE ja_event SET summary=j->>'summary',arrival_note=j->>'arrival_note',cover_mode=j->>'cover_mode' WHERE event_id=eid;
 UPDATE ja_event_image SET event_id=NULL,sort_order=NULL WHERE event_id=eid;
 FOR x IN SELECT value FROM jsonb_array_elements(j->'images') LOOP
  n:=n+1;
  UPDATE ja_event_image SET event_id=eid,sort_order=n WHERE owner_id=uid AND event_id IS NULL AND file_key=x#>>'{}';
  IF NOT FOUND THEN RAISE EXCEPTION 'JA_IMAGE'; END IF;
 END LOOP;
 IF n=0 AND j->>'cover_mode'='upload' THEN RAISE EXCEPTION 'JA_IMAGE'; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(j->'slots') LOOP
  sid:=(x->>'session_id')::bigint; cap:=(x->>'capacity')::integer;
  a:=(x->>'start_at')::timestamp; b:=(x->>'end_at')::timestamp;
  IF sid IS NULL THEN sid:=ja_session_change(k,eid,NULL,'add',a,b);
  ELSE
   SELECT * INTO oldrow FROM ja_catalog WHERE event_id=eid AND session_id=sid;
   IF NOT FOUND OR sid=ANY(keep) THEN RAISE EXCEPTION 'JA_SESSION'; END IF;
   IF oldrow.reserved_count>0 AND (coalesce(cap,0)<oldrow.reserved_count OR a<>oldrow.start_at OR b<>oldrow.end_at OR coalesce(x->>'session_status','open')<>'open') THEN RAISE EXCEPTION 'JA_BOOKED'; END IF;
   IF a IS DISTINCT FROM oldrow.start_at OR b IS DISTINCT FROM oldrow.end_at THEN PERFORM ja_session_change(k,eid,sid,'edit',a,b); END IF;
  END IF;
  UPDATE ja_session SET capacity=cap,session_status=coalesce(x->>'session_status','open') WHERE session_id=sid;
  keep:=array_append(keep,sid);
 END LOOP;
 FOR sid IN SELECT session_id FROM ja_session WHERE event_id=eid AND NOT(session_id=ANY(keep)) LOOP
  IF NOT coalesce((j->'removed_ids') ? CAST(sid AS text),false) THEN RAISE EXCEPTION 'JA_STALE'; END IF;
  PERFORM ja_session_change(k,eid,sid,'delete',NULL,NULL);
 END LOOP;
 RETURN ja_status(k,eid,j->>'publish_status');
END $KES_$;

/
\set SQLTERM ;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ja_event; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_event (
    event_id bigint NOT NULL,
    venue_id bigint NOT NULL,
    event_name character varying(100 char) NOT NULL,
    category character varying(8 char) NOT NULL,
    description character varying(1000 char) NOT NULL,
    summary character varying(140 char),
    arrival_note character varying(200 char),
    cover_mode text DEFAULT 'auto'::text NOT NULL,
    publish_status text DEFAULT 'published'::text NOT NULL,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT ja_event_category_check CHECK (((category)::text = ANY ((ARRAY['展览'::varchar, '演出'::varchar, '市集'::varchar])::text[]))),
    CONSTRAINT ja_event_cover_mode_check CHECK ((cover_mode = ANY (ARRAY['auto'::text, 'upload'::text]))),
    CONSTRAINT ja_event_description_check CHECK ((length(btrim((description)::text, true)) > 0)),
    CONSTRAINT ja_event_event_name_check CHECK ((length(btrim((event_name)::text, true)) > 0)),
    CONSTRAINT ja_event_publish_status_check CHECK ((publish_status = ANY (ARRAY['draft'::text, 'published'::text, 'offline'::text])))
);


--
-- Name: ja_session; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_session (
    session_id bigint NOT NULL,
    event_id bigint NOT NULL,
    start_at timestamp without time zone NOT NULL,
    end_at timestamp without time zone NOT NULL,
    capacity integer,
    session_status text DEFAULT 'open'::text NOT NULL,
    CONSTRAINT ja_session_capacity_check CHECK (((capacity >= 1) AND (capacity <= 9999))),
    CONSTRAINT ja_session_check CHECK ((end_at > start_at)),
    CONSTRAINT ja_session_session_status_check CHECK ((session_status = ANY (ARRAY['open'::text, 'cancelled'::text])))
);


--
-- Name: ja_venue; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_venue (
    venue_id bigint NOT NULL,
    owner_id bigint NOT NULL,
    owner_role character varying(12 char) DEFAULT 'merchant'::varchar NOT NULL,
    venue_name character varying(80 char) NOT NULL,
    address_text character varying(160 char) NOT NULL,
    map_x integer NOT NULL,
    map_y integer NOT NULL,
    CONSTRAINT ja_venue_address_text_check CHECK ((length(btrim((address_text)::text, true)) > 0)),
    CONSTRAINT ja_venue_map_x_check CHECK (((map_x >= 0) AND (map_x <= 1000))),
    CONSTRAINT ja_venue_map_y_check CHECK (((map_y >= 0) AND (map_y <= 700))),
    CONSTRAINT ja_venue_owner_role_check CHECK (((owner_role)::text = 'merchant'::text)),
    CONSTRAINT ja_venue_venue_name_check CHECK ((length(btrim((venue_name)::text, true)) > 0))
);


--
-- Name: ja_activity; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_activity AS
 SELECT s.session_id,
    e.event_id,
    v.venue_id,
    e.event_name,
    e.category,
    e.description,
    v.venue_name,
    v.address_text,
    v.map_x,
    v.map_y,
    s.start_at,
    s.end_at
   FROM ((ja_v1.ja_session s
     JOIN ja_v1.ja_event e ON ((e.event_id = s.event_id)))
     JOIN ja_v1.ja_venue v ON ((v.venue_id = e.venue_id)));


--
-- Name: ja_booking; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_booking (
    session_id bigint NOT NULL,
    visitor_id bigint NOT NULL,
    booked_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: ja_event_image; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_event_image (
    file_key character varying(200 char) NOT NULL,
    owner_id bigint NOT NULL,
    event_id bigint,
    sort_order integer,
    photo text,
    CONSTRAINT ja_event_image_file_key_check CHECK (((file_key)::text ~ '^[A-Za-z0-9_-][A-Za-z0-9_.-]*$'::text)),
    CONSTRAINT ja_event_image_sort_order_check CHECK (((sort_order >= 1) AND (sort_order <= 4)))
);


--
-- Name: ja_reservation; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_reservation (
    session_id bigint NOT NULL,
    user_id bigint NOT NULL,
    reserved_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    cancelled_at timestamp without time zone
);


--
-- Name: ja_catalog; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_catalog AS
 SELECT a.session_id,
    a.event_id,
    a.venue_id,
    a.event_name,
    a.category,
    a.description,
    a.venue_name,
    a.address_text,
    a.map_x,
    a.map_y,
    a.start_at,
    a.end_at,
    e.summary,
    e.arrival_note,
    e.cover_mode,
    e.publish_status,
    s.session_status,
    s.capacity,
    (s.capacity IS NOT NULL) AS reservation_required,
    ( SELECT (count(*))::integer AS count
           FROM ja_v1.ja_reservation b
          WHERE ((b.session_id = a.session_id) AND (b.cancelled_at IS NULL))) AS reserved_count,
    COALESCE(( SELECT jsonb_agg(i.file_key ORDER BY i.sort_order) AS jsonb_agg
           FROM ja_v1.ja_event_image i
          WHERE (i.event_id = e.event_id)), '[]'::jsonb) AS images,
    ((e.publish_status = 'published'::text) AND (s.session_status = 'open'::text)) AS visible
   FROM ((ja_v1.ja_activity a
     JOIN ja_v1.ja_event e USING (event_id))
     JOIN ja_v1.ja_session s USING (session_id));


--
-- Name: ja_event_extra; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_event_extra (
    event_id bigint NOT NULL,
    more_text text,
    note text,
    capacity integer DEFAULT 0 NOT NULL,
    CONSTRAINT ja_event_extra_capacity_check CHECK ((capacity >= 0))
);


--
-- Name: ja_event_photo; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_event_photo (
    event_id bigint NOT NULL,
    position_no integer NOT NULL,
    photo text NOT NULL,
    CONSTRAINT ja_event_photo_position_no_check CHECK ((position_no > 0))
);


--
-- Name: ja_demo0_listing; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_demo0_listing AS
 SELECT a.session_id,
    a.event_id,
    a.venue_id,
    a.event_name,
    a.category,
    a.description,
    a.venue_name,
    a.address_text,
    a.map_x,
    a.map_y,
    a.start_at,
    a.end_at,
    "concat"((a.description)::text, e.more_text) AS full_description,
    e.note,
    COALESCE(e.capacity, 0) AS capacity,
    ( SELECT count(*) AS count
           FROM ja_v1.ja_booking b
          WHERE (b.session_id = a.session_id)) AS booked,
    ( SELECT json_agg(p.photo ORDER BY p.position_no) AS json_agg
           FROM ja_v1.ja_event_photo p
          WHERE (p.event_id = a.event_id)) AS photos
   FROM (ja_v1.ja_activity a
     LEFT JOIN ja_v1.ja_event_extra e ON ((e.event_id = a.event_id)));


--
-- Name: ja_user; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_user (
    user_id bigint NOT NULL,
    platform_key character varying(128 char) NOT NULL,
    role_code character varying(12 char) NOT NULL,
    CONSTRAINT ja_user_platform_key_check CHECK ((length(btrim((platform_key)::text, true)) > 0)),
    CONSTRAINT ja_user_role_code_check CHECK (((role_code)::text = ANY ((ARRAY['merchant'::varchar, 'visitor'::varchar])::text[])))
);


--
-- Name: ja_me12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_me12 AS
 SELECT ja_user.user_id,
    ja_user.role_code
   FROM ja_v1.ja_user
  WHERE ((ja_user.platform_key)::text = kesplus_platform."user"('userId'::public.user_attr));


--
-- Name: ja_places12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_places12 AS
 SELECT ja_venue.venue_id,
    ja_venue.owner_id,
    ja_venue.owner_role,
    ja_venue.venue_name,
    ja_venue.address_text,
    ja_venue.map_x,
    ja_venue.map_y
   FROM ja_v1.ja_venue
  WHERE (ja_venue.owner_id = ( SELECT ja_me12.user_id
           FROM ja_v1.ja_me12
          WHERE ((ja_me12.role_code)::text = 'merchant'::text)))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_events12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_events12 AS
 SELECT ja_event.event_id,
    ja_event.venue_id,
    ja_event.event_name,
    ja_event.category,
    ja_event.description,
    ja_event.summary,
    ja_event.arrival_note,
    ja_event.cover_mode,
    ja_event.publish_status,
    ja_event.updated_at
   FROM ja_v1.ja_event
  WHERE (ja_event.venue_id IN ( SELECT ja_places12.venue_id
           FROM ja_v1.ja_places12))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_mine12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_mine12 AS
 SELECT ja_reservation.session_id,
    ja_reservation.user_id,
    ja_reservation.reserved_at,
    ja_reservation.cancelled_at
   FROM ja_v1.ja_reservation
  WHERE (ja_reservation.user_id = ( SELECT ja_me12.user_id
           FROM ja_v1.ja_me12
          WHERE ((ja_me12.role_code)::text = 'visitor'::text)))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_my_listing; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_my_listing AS
 SELECT a.session_id,
    a.event_id,
    a.venue_id,
    a.event_name,
    a.category,
    a.description,
    a.venue_name,
    a.address_text,
    a.map_x,
    a.map_y,
    a.start_at,
    a.end_at,
        CASE
            WHEN ((x.more_text IS NOT NULL) AND ("position"((a.description)::text, x.more_text) = 0)) THEN "concat"((a.description)::text, x.more_text)
            ELSE (a.description)::text
        END AS full_description,
    e.arrival_note AS note,
    COALESCE(c.capacity, 0) AS capacity,
    (c.reserved_count)::bigint AS booked,
    ( SELECT json_agg(json_build_object('key', p.file_key, 'src', p.photo) ORDER BY p.sort_order) AS json_agg
           FROM ja_v1.ja_event_image p
          WHERE ((p.event_id = a.event_id) AND (p.owner_id = v.owner_id) AND (p.photo IS NOT NULL))) AS photos,
    (EXISTS ( SELECT 1
           FROM ja_v1.ja_reservation b
          WHERE ((b.session_id = a.session_id) AND (b.user_id = u.user_id) AND (b.cancelled_at IS NULL)))) AS mine,
    c.publish_status,
    c.session_status,
    c.visible,
    e.summary,
    (e.cover_mode = 'auto'::text) AS auto
   FROM (((((ja_v1.ja_activity a
     JOIN ja_v1.ja_catalog c ON ((c.session_id = a.session_id)))
     JOIN ja_v1.ja_event e ON ((e.event_id = a.event_id)))
     LEFT JOIN ja_v1.ja_event_extra x ON ((x.event_id = a.event_id)))
     JOIN ja_v1.ja_venue v ON ((v.venue_id = a.venue_id)))
     JOIN ja_v1.ja_user u ON (((u.platform_key)::text = kesplus_platform."user"('userId'::public.user_attr))))
  WHERE ((((u.role_code)::text = 'visitor'::text) AND c.visible) OR (((u.role_code)::text = 'merchant'::text) AND (v.owner_id = u.user_id)));


--
-- Name: ja_trip; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_trip (
    trip_id bigint NOT NULL,
    visitor_id bigint NOT NULL,
    visitor_role character varying(12 char) DEFAULT 'visitor'::varchar NOT NULL,
    trip_date date NOT NULL,
    CONSTRAINT ja_trip_visitor_role_check CHECK (((visitor_role)::text = 'visitor'::text))
);


--
-- Name: ja_my_trips12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_my_trips12 AS
 SELECT ja_trip.trip_id,
    ja_trip.visitor_id,
    ja_trip.visitor_role,
    ja_trip.trip_date
   FROM ja_v1.ja_trip
  WHERE (ja_trip.visitor_id = ( SELECT ja_me12.user_id
           FROM ja_v1.ja_me12
          WHERE ((ja_me12.role_code)::text = 'visitor'::text)))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_trip_item; Type: TABLE; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE TABLE ja_v1.ja_trip_item (
    trip_id bigint NOT NULL,
    session_id bigint NOT NULL,
    stop_no integer NOT NULL,
    CONSTRAINT ja_trip_item_stop_no_check CHECK (((stop_no >= 1) AND (stop_no <= 4)))
);


--
-- Name: ja_my_stops12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_my_stops12 AS
 SELECT ja_trip_item.trip_id,
    ja_trip_item.session_id,
    ja_trip_item.stop_no
   FROM ja_v1.ja_trip_item
  WHERE (ja_trip_item.trip_id IN ( SELECT ja_my_trips12.trip_id
           FROM ja_v1.ja_my_trips12))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_new_id; Type: SEQUENCE; Schema: ja_v1; Owner: -
--

CREATE SEQUENCE ja_v1.ja_new_id
    START WITH 10000
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ja_pictures12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_pictures12 AS
 SELECT ja_event_image.file_key,
    ja_event_image.owner_id,
    ja_event_image.event_id,
    ja_event_image.sort_order,
    ja_event_image.photo
   FROM ja_v1.ja_event_image
  WHERE ((ja_event_image.owner_id = ( SELECT ja_me12.user_id
           FROM ja_v1.ja_me12
          WHERE ((ja_me12.role_code)::text = 'merchant'::text))) AND (ja_event_image.event_id IN ( SELECT ja_events12.event_id
           FROM ja_v1.ja_events12)))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_public; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_public AS
 SELECT ja_catalog.session_id,
    ja_catalog.event_id,
    ja_catalog.venue_id,
    ja_catalog.event_name,
    ja_catalog.category,
    ja_catalog.description,
    ja_catalog.venue_name,
    ja_catalog.address_text,
    ja_catalog.map_x,
    ja_catalog.map_y,
    ja_catalog.start_at,
    ja_catalog.end_at,
    ja_catalog.summary,
    ja_catalog.arrival_note,
    ja_catalog.cover_mode,
    ja_catalog.publish_status,
    ja_catalog.session_status,
    ja_catalog.capacity,
    ja_catalog.reservation_required,
    ja_catalog.reserved_count,
    ja_catalog.images,
    ja_catalog.visible
   FROM ja_v1.ja_catalog
  WHERE ja_catalog.visible;


--
-- Name: ja_slots12; Type: VIEW; Schema: ja_v1; Owner: -
--

SET escape = off;
CREATE FORCE VIEW ja_v1.ja_slots12 AS
 SELECT ja_session.session_id,
    ja_session.event_id,
    ja_session.start_at,
    ja_session.end_at,
    ja_session.capacity,
    ja_session.session_status
   FROM ja_v1.ja_session
  WHERE (ja_session.event_id IN ( SELECT ja_events12.event_id
           FROM ja_v1.ja_events12))
  WITH LOCAL CHECK OPTION;


--
-- Name: ja_booking ja_booking_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_booking
    ADD CONSTRAINT ja_booking_pkey PRIMARY KEY (session_id, visitor_id);


--
-- Name: ja_event_extra ja_event_extra_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_extra
    ADD CONSTRAINT ja_event_extra_pkey PRIMARY KEY (event_id);


--
-- Name: ja_event_image ja_event_image_event_id_sort_order_key; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_image
    ADD CONSTRAINT ja_event_image_event_id_sort_order_key UNIQUE (event_id, sort_order);


--
-- Name: ja_event_image ja_event_image_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_image
    ADD CONSTRAINT ja_event_image_pkey PRIMARY KEY (file_key);


--
-- Name: ja_event_photo ja_event_photo_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_photo
    ADD CONSTRAINT ja_event_photo_pkey PRIMARY KEY (event_id, position_no);


--
-- Name: ja_event ja_event_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event
    ADD CONSTRAINT ja_event_pkey PRIMARY KEY (event_id);


--
-- Name: ja_reservation ja_reservation_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_reservation
    ADD CONSTRAINT ja_reservation_pkey PRIMARY KEY (session_id, user_id);


--
-- Name: ja_session ja_session_event_id_start_at_key; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_session
    ADD CONSTRAINT ja_session_event_id_start_at_key UNIQUE (event_id, start_at);


--
-- Name: ja_session ja_session_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_session
    ADD CONSTRAINT ja_session_pkey PRIMARY KEY (session_id);


--
-- Name: ja_trip_item ja_trip_item_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_trip_item
    ADD CONSTRAINT ja_trip_item_pkey PRIMARY KEY (trip_id, session_id);


--
-- Name: ja_trip_item ja_trip_item_trip_id_stop_no_key; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_trip_item
    ADD CONSTRAINT ja_trip_item_trip_id_stop_no_key UNIQUE (trip_id, stop_no);


--
-- Name: ja_trip ja_trip_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_trip
    ADD CONSTRAINT ja_trip_pkey PRIMARY KEY (trip_id);


--
-- Name: ja_user ja_user_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_user
    ADD CONSTRAINT ja_user_pkey PRIMARY KEY (user_id);


--
-- Name: ja_user ja_user_platform_key_key; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_user
    ADD CONSTRAINT ja_user_platform_key_key UNIQUE (platform_key);


--
-- Name: ja_user ja_user_user_id_role_code_key; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_user
    ADD CONSTRAINT ja_user_user_id_role_code_key UNIQUE (user_id, role_code);


--
-- Name: ja_venue ja_venue_pkey; Type: CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_venue
    ADD CONSTRAINT ja_venue_pkey PRIMARY KEY (venue_id);


--
-- Name: ja_event_venue_idx; Type: INDEX; Schema: ja_v1; Owner: -
--

CREATE INDEX ja_event_venue_idx ON ja_v1.ja_event USING btree (venue_id);


--
-- Name: ja_item_session_idx; Type: INDEX; Schema: ja_v1; Owner: -
--

CREATE INDEX ja_item_session_idx ON ja_v1.ja_trip_item USING btree (session_id);


--
-- Name: ja_res_user; Type: INDEX; Schema: ja_v1; Owner: -
--

CREATE INDEX ja_res_user ON ja_v1.ja_reservation USING btree (user_id, cancelled_at);


--
-- Name: ja_session_time_idx; Type: INDEX; Schema: ja_v1; Owner: -
--

CREATE INDEX ja_session_time_idx ON ja_v1.ja_session USING btree (start_at, session_id);


--
-- Name: ja_trip_owner_idx; Type: INDEX; Schema: ja_v1; Owner: -
--

CREATE INDEX ja_trip_owner_idx ON ja_v1.ja_trip USING btree (visitor_id, trip_date);


--
-- Name: ja_venue_owner_idx; Type: INDEX; Schema: ja_v1; Owner: -
--

CREATE INDEX ja_venue_owner_idx ON ja_v1.ja_venue USING btree (owner_id);


--
-- Name: ja_trip_item ja_trip_available; Type: TRIGGER; Schema: ja_v1; Owner: -
--

\set SQLTERM /
CREATE OR REPLACE TRIGGER ja_trip_available BEFORE INSERT ON ja_v1.ja_trip_item FOR EACH ROW EXECUTE FUNCTION ja_v1.ja_visible_trip();

/
\set SQLTERM ;


--
-- Name: ja_booking ja_booking_session_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_booking
    ADD CONSTRAINT ja_booking_session_id_fkey FOREIGN KEY (session_id) REFERENCES ja_v1.ja_session(session_id) ON DELETE CASCADE;


--
-- Name: ja_booking ja_booking_visitor_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_booking
    ADD CONSTRAINT ja_booking_visitor_id_fkey FOREIGN KEY (visitor_id) REFERENCES ja_v1.ja_user(user_id);


--
-- Name: ja_event_extra ja_event_extra_event_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_extra
    ADD CONSTRAINT ja_event_extra_event_id_fkey FOREIGN KEY (event_id) REFERENCES ja_v1.ja_event(event_id) ON DELETE CASCADE;


--
-- Name: ja_event_image ja_event_image_event_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_image
    ADD CONSTRAINT ja_event_image_event_id_fkey FOREIGN KEY (event_id) REFERENCES ja_v1.ja_event(event_id) ON DELETE SET NULL;


--
-- Name: ja_event_image ja_event_image_owner_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_image
    ADD CONSTRAINT ja_event_image_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES ja_v1.ja_user(user_id);


--
-- Name: ja_event_photo ja_event_photo_event_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event_photo
    ADD CONSTRAINT ja_event_photo_event_id_fkey FOREIGN KEY (event_id) REFERENCES ja_v1.ja_event(event_id) ON DELETE CASCADE;


--
-- Name: ja_event ja_event_venue_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_event
    ADD CONSTRAINT ja_event_venue_id_fkey FOREIGN KEY (venue_id) REFERENCES ja_v1.ja_venue(venue_id);


--
-- Name: ja_reservation ja_reservation_session_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_reservation
    ADD CONSTRAINT ja_reservation_session_id_fkey FOREIGN KEY (session_id) REFERENCES ja_v1.ja_session(session_id);


--
-- Name: ja_reservation ja_reservation_user_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_reservation
    ADD CONSTRAINT ja_reservation_user_id_fkey FOREIGN KEY (user_id) REFERENCES ja_v1.ja_user(user_id);


--
-- Name: ja_session ja_session_event_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_session
    ADD CONSTRAINT ja_session_event_id_fkey FOREIGN KEY (event_id) REFERENCES ja_v1.ja_event(event_id);


--
-- Name: ja_trip_item ja_trip_item_session_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_trip_item
    ADD CONSTRAINT ja_trip_item_session_id_fkey FOREIGN KEY (session_id) REFERENCES ja_v1.ja_session(session_id);


--
-- Name: ja_trip_item ja_trip_item_trip_id_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_trip_item
    ADD CONSTRAINT ja_trip_item_trip_id_fkey FOREIGN KEY (trip_id) REFERENCES ja_v1.ja_trip(trip_id);


--
-- Name: ja_trip ja_trip_visitor_id_visitor_role_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_trip
    ADD CONSTRAINT ja_trip_visitor_id_visitor_role_fkey FOREIGN KEY (visitor_id, visitor_role) REFERENCES ja_v1.ja_user(user_id, role_code);


--
-- Name: ja_venue ja_venue_owner_id_owner_role_fkey; Type: FK CONSTRAINT; Schema: ja_v1; Owner: -
--

ALTER TABLE ONLY ja_v1.ja_venue
    ADD CONSTRAINT ja_venue_owner_id_owner_role_fkey FOREIGN KEY (owner_id, owner_role) REFERENCES ja_v1.ja_user(user_id, role_code);


--
-- Kingbase database dump complete
--


REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA ja_v1 FROM PUBLIC;
