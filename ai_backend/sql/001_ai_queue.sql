BEGIN;
CREATE TABLE sth_private.ai_queue (
 report_id uuid PRIMARY KEY REFERENCES public.reports(id) ON DELETE CASCADE,
 state text NOT NULL DEFAULT 'pending' CHECK (state IN ('pending','processing','completed','failed')),
 attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE sth_private.ai_queue ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON sth_private.ai_queue FROM PUBLIC, anon, authenticated;
CREATE INDEX idx_sth_ai_queue_pending ON sth_private.ai_queue(created_at) WHERE state='pending';
CREATE FUNCTION sth_private.enqueue_ai_report() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 INSERT INTO sth_private.ai_queue(report_id) VALUES (NEW.id)
 ON CONFLICT (report_id) DO NOTHING;
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION sth_private.enqueue_ai_report() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER sth_enqueue_ai_report AFTER INSERT ON public.reports
FOR EACH ROW EXECUTE FUNCTION sth_private.enqueue_ai_report();
INSERT INTO sth_private.ai_queue(report_id)
SELECT id FROM public.reports ON CONFLICT (report_id) DO NOTHING;
COMMIT;
