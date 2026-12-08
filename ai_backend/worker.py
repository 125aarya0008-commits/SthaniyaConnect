import os
import psycopg
from psycopg.types.json import Jsonb

def process_batch(analyze, limit=10):
    dsn = os.environ.get("STH_WORKER_DSN")
    if not dsn:
        raise RuntimeError("Worker database not configured")
    completed = 0
    with psycopg.connect(dsn, sslmode="verify-full", sslrootcert="system", connect_timeout=10, autocommit=True) as conn:
        conn.execute("SET statement_timeout = '15s'")
        for _ in range(min(limit, 10)):
            row = conn.execute("SELECT * FROM public.sth_ai_claim()").fetchone()
            if row is None:
                break
            report_id, note, category, lease = row
            result = analyze(note, category)
            saved = conn.execute("SELECT public.sth_ai_finish(%s,%s,%s)", (report_id, lease, Jsonb(result))).fetchone()[0]
            if saved:
                completed += 1
    return {"completed": completed}
