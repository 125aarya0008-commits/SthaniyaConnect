BEGIN;
ALTER TABLE sth_private.ai_queue ADD COLUMN lease_token uuid, ADD COLUMN lease_until timestamptz;
CREATE ROLE sth_ai_worker NOLOGIN;
CREATE FUNCTION public.sth_ai_claim() RETURNS TABLE(report_id uuid, note text, category text, lease_token uuid)
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 UPDATE sth_private.ai_queue q SET state='failed',updated_at=now(),lease_token=NULL,lease_until=NULL
 WHERE q.state='processing' AND q.lease_until<=now() AND q.attempts>=3;
 RETURN QUERY
 WITH picked AS (
 SELECT q.report_id FROM sth_private.ai_queue q
 WHERE (q.state='pending' OR (q.state='processing' AND q.lease_until<=now())) AND q.attempts<3
 ORDER BY q.created_at,q.report_id LIMIT 1 FOR UPDATE SKIP LOCKED
 ), claimed AS (
 UPDATE sth_private.ai_queue q SET state='processing',attempts=q.attempts+1,lease_token=gen_random_uuid(),lease_until=now()+interval '5 minutes',updated_at=now()
 FROM picked p WHERE q.report_id=p.report_id RETURNING q.report_id,q.lease_token
 )
 SELECT c.report_id,coalesce(r.note,''),CASE WHEN r.type IN ('power','water','streetlight','other') THEN r.type ELSE 'other' END,c.lease_token FROM claimed c JOIN public.reports r ON r.id=c.report_id;
END; $$;
CREATE FUNCTION public.sth_ai_finish(p_id uuid,p_lease uuid,p_result jsonb) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 PERFORM 1 FROM sth_private.ai_queue q WHERE q.report_id=p_id AND q.state='processing' AND q.lease_token=p_lease AND q.lease_until>now() FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 INSERT INTO sth_private.ai_analysis(report_id,predicted_category,predicted_severity,suspicious_reasons,recommended_action,requires_human_review,model_name,model_version)
 VALUES(p_id,p_result->>'predicted_category',(p_result->>'predicted_severity')::integer,coalesce(p_result->'suspicious_reasons','[]'::jsonb),p_result->>'recommended_action',true,'keyword-baseline','0.1.0');
 UPDATE sth_private.ai_queue SET state='completed',lease_token=NULL,lease_until=NULL,updated_at=now() WHERE report_id=p_id;
 RETURN true;
END; $$;
REVOKE ALL ON FUNCTION public.sth_ai_claim(),public.sth_ai_finish(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA public TO sth_ai_worker;
GRANT EXECUTE ON FUNCTION public.sth_ai_claim(),public.sth_ai_finish(uuid,uuid,jsonb) TO sth_ai_worker;
COMMIT;
