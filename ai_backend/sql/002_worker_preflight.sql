SELECT
 to_regclass('sth_private.ai_queue') IS NOT NULL AS queue_exists,
 to_regclass('sth_private.ai_analysis') IS NOT NULL AS analysis_exists,
 EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.reports'::regclass AND tgname='sth_enqueue_ai_report' AND tgenabled IN ('O','A')) AS enqueue_trigger_enabled;
