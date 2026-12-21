-- Additive migration. Existing ads and accounts are preserved.
-- The deployed application currently has no moderation or account-request tables.
CREATE SCHEMA IF NOT EXISTS koteka_private;
REVOKE ALL ON SCHEMA koteka_private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA koteka_private TO authenticated;

CREATE TABLE public.koteka_user_blocks (
  blocker_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  label text NOT NULL CHECK (char_length(label) BETWEEN 1 AND 120),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);
CREATE INDEX koteka_user_blocks_reverse_idx ON public.koteka_user_blocks(blocked_id, blocker_id);
ALTER TABLE public.koteka_user_blocks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.koteka_user_blocks FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON public.koteka_user_blocks TO authenticated;
GRANT INSERT (blocked_id, label) ON public.koteka_user_blocks TO authenticated;
GRANT ALL ON public.koteka_user_blocks TO service_role;
CREATE POLICY koteka_blocks_read_own ON public.koteka_user_blocks FOR SELECT TO authenticated
  USING (blocker_id = (SELECT auth.uid()));
CREATE POLICY koteka_blocks_create_own ON public.koteka_user_blocks FOR INSERT TO authenticated
  WITH CHECK (blocker_id = (SELECT auth.uid()));
CREATE POLICY koteka_blocks_delete_own ON public.koteka_user_blocks FOR DELETE TO authenticated
  USING (blocker_id = (SELECT auth.uid()));

-- Only inspect the caller's own blocking relationship. Reverse rows remain private
-- (the helper is outside the exposed PostgREST schemas).
CREATE FUNCTION koteka_private.is_blocked(other_user uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT auth.uid() IS NOT NULL AND other_user IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.koteka_user_blocks b
    WHERE (b.blocker_id = auth.uid() AND b.blocked_id = other_user)
       OR (b.blocked_id = auth.uid() AND b.blocker_id = other_user)
  );
$$;
REVOKE ALL ON FUNCTION koteka_private.is_blocked(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION koteka_private.is_blocked(uuid) TO authenticated;
CREATE POLICY koteka_hide_blocked_ads ON public.annonces AS RESTRICTIVE
  FOR SELECT TO authenticated USING (NOT koteka_private.is_blocked(user_id));
CREATE POLICY koteka_hide_blocked_conversations ON public.conversations AS RESTRICTIVE
  FOR SELECT TO authenticated USING (
    NOT koteka_private.is_blocked(buyer_id) AND NOT koteka_private.is_blocked(seller_id)
  );
CREATE POLICY koteka_no_blocked_conversation ON public.conversations AS RESTRICTIVE
  FOR INSERT TO authenticated WITH CHECK (
    NOT koteka_private.is_blocked(buyer_id) AND NOT koteka_private.is_blocked(seller_id)
  );
-- Existing message read/insert policies already require a visible conversation.
-- Explicit restrictive checks also protect against future changes to permissive policies.
CREATE POLICY koteka_no_blocked_message ON public.messages AS RESTRICTIVE
  FOR INSERT TO authenticated WITH CHECK (
    sender_id = (SELECT auth.uid()) AND EXISTS (
      SELECT 1 FROM public.conversations c WHERE c.id = messages.conversation_id
      AND ((SELECT auth.uid()) IN (c.buyer_id, c.seller_id))
      AND NOT koteka_private.is_blocked(c.buyer_id)
      AND NOT koteka_private.is_blocked(c.seller_id)
    )
  );

CREATE TABLE public.koteka_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  target_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  target_kind text NOT NULL CHECK (target_kind IN ('annonce','utilisateur','message')),
  annonce_id bigint,
  message_id uuid,
  reason text NOT NULL CHECK (reason IN ('Fraude ou arnaque','Contenu interdit','Harcèlement ou menace','Spam','Informations trompeuses','Autre')),
  details text CHECK (char_length(details) <= 500),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','reviewing','resolved','dismissed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  CHECK (reporter_id <> target_user_id),
  CHECK (
    (target_kind = 'annonce' AND annonce_id IS NOT NULL AND message_id IS NULL) OR
    (target_kind = 'message' AND message_id IS NOT NULL AND annonce_id IS NULL) OR
    (target_kind = 'utilisateur' AND annonce_id IS NULL AND message_id IS NULL)
  ),
  UNIQUE NULLS NOT DISTINCT (reporter_id, target_user_id, target_kind, annonce_id, message_id)
);
CREATE INDEX koteka_reports_pending_idx ON public.koteka_reports(status, created_at);
CREATE INDEX koteka_reports_target_idx ON public.koteka_reports(target_user_id);
ALTER TABLE public.koteka_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.koteka_reports FROM PUBLIC, anon, authenticated;
GRANT INSERT (target_user_id, target_kind, annonce_id, message_id, reason, details)
  ON public.koteka_reports TO authenticated;
GRANT ALL ON public.koteka_reports TO service_role;
CREATE POLICY koteka_reports_create_own ON public.koteka_reports FOR INSERT TO authenticated
WITH CHECK (
  reporter_id = (SELECT auth.uid()) AND target_user_id <> (SELECT auth.uid())
  AND (
    (target_kind = 'annonce' AND EXISTS (
      SELECT 1 FROM public.annonces a WHERE a.id = koteka_reports.annonce_id AND a.user_id = koteka_reports.target_user_id
    ))
    OR (target_kind = 'message' AND EXISTS (
      SELECT 1 FROM public.messages m JOIN public.conversations c ON c.id = m.conversation_id
      WHERE m.id = koteka_reports.message_id AND m.sender_id = koteka_reports.target_user_id
        AND ((SELECT auth.uid()) IN (c.buyer_id, c.seller_id))
    ))
    OR (target_kind = 'utilisateur' AND (
      EXISTS (SELECT 1 FROM public.annonces a WHERE a.user_id = koteka_reports.target_user_id)
      OR EXISTS (SELECT 1 FROM public.conversations c
        WHERE ((SELECT auth.uid()) = c.buyer_id AND koteka_reports.target_user_id = c.seller_id)
           OR ((SELECT auth.uid()) = c.seller_id AND koteka_reports.target_user_id = c.buyer_id))
    ))
  )
);

-- Limit abusive repeated submissions per authenticated account. Serializing
-- per reporter avoids concurrent inserts bypassing the daily limit.
CREATE FUNCTION koteka_private.limit_report_rate()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.reporter_id::text, 40271));
  IF (SELECT count(*) FROM public.koteka_reports r
      WHERE r.reporter_id = NEW.reporter_id AND r.created_at >= now() - interval '24 hours') >= 20
  THEN
    RAISE EXCEPTION 'Report limit reached' USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION koteka_private.limit_report_rate() FROM PUBLIC, anon, authenticated;
CREATE INDEX koteka_reports_reporter_recent_idx ON public.koteka_reports(reporter_id, created_at);
CREATE TRIGGER koteka_report_rate BEFORE INSERT ON public.koteka_reports
  FOR EACH ROW EXECUTE FUNCTION koteka_private.limit_report_rate();

-- A private outbox records each accepted report once. No message body or contact
-- details are copied. The email delivery worker will use a verified sender.
CREATE TABLE koteka_private.report_alert_outbox (
  report_id uuid NOT NULL REFERENCES public.koteka_reports(id) ON DELETE CASCADE,
  recipient_slot smallint NOT NULL CHECK (recipient_slot IN (1, 2)),
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  next_attempt_at timestamptz NOT NULL DEFAULT now(),
  lease_until timestamptz,
  lease_token uuid,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  last_error text CHECK (char_length(last_error) <= 100),
  PRIMARY KEY (report_id, recipient_slot)
);
CREATE INDEX koteka_alert_pending_idx ON koteka_private.report_alert_outbox(next_attempt_at)
  WHERE sent_at IS NULL;
ALTER TABLE koteka_private.report_alert_outbox ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON koteka_private.report_alert_outbox FROM PUBLIC, anon, authenticated;
CREATE FUNCTION koteka_private.enqueue_report_alert()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO koteka_private.report_alert_outbox(report_id, recipient_slot)
  VALUES (NEW.id, 1), (NEW.id, 2);
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION koteka_private.enqueue_report_alert() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER koteka_report_alert AFTER INSERT ON public.koteka_reports
  FOR EACH ROW EXECUTE FUNCTION koteka_private.enqueue_report_alert();

-- Only the service-role worker may lease or acknowledge email deliveries.
CREATE FUNCTION public.koteka_claim_report_alerts(p_limit integer DEFAULT 10)
RETURNS TABLE(report_id uuid, recipient_slot smallint, lease_token uuid,
  target_kind text, reason text)
LANGUAGE sql SECURITY INVOKER SET search_path = '' AS $$
  WITH candidates AS (
    SELECT o.report_id, o.recipient_slot
    FROM koteka_private.report_alert_outbox o
    WHERE o.sent_at IS NULL AND o.attempts < 8 AND o.next_attempt_at <= now()
      AND (o.lease_until IS NULL OR o.lease_until < now())
    ORDER BY o.created_at, o.recipient_slot
    LIMIT least(10, greatest(1, coalesce(p_limit, 10))) FOR UPDATE SKIP LOCKED
  ), claimed AS (
    UPDATE koteka_private.report_alert_outbox o
    SET lease_until = now() + interval '5 minutes',
        lease_token = gen_random_uuid(), attempts = o.attempts + 1
    FROM candidates c
    WHERE o.report_id = c.report_id AND o.recipient_slot = c.recipient_slot
    RETURNING o.report_id, o.recipient_slot, o.lease_token
  )
  SELECT c.report_id, c.recipient_slot, c.lease_token, r.target_kind, r.reason
  FROM claimed c JOIN public.koteka_reports r ON r.id = c.report_id;
$$;
GRANT USAGE ON SCHEMA koteka_private TO service_role;
GRANT SELECT, UPDATE ON koteka_private.report_alert_outbox TO service_role;
REVOKE ALL ON FUNCTION public.koteka_claim_report_alerts(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.koteka_claim_report_alerts(integer) TO service_role;

CREATE FUNCTION public.koteka_finish_report_alert(p_report_id uuid, p_slot smallint,
  p_token uuid, p_success boolean, p_error text DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
  UPDATE koteka_private.report_alert_outbox o
  SET sent_at = CASE WHEN p_success THEN now() ELSE NULL END,
      last_error = CASE WHEN p_success THEN NULL ELSE left(coalesce(p_error, 'delivery_failed'),100) END,
      next_attempt_at = now() + make_interval(mins => least(60, power(2, o.attempts)::integer)),
      lease_until = NULL, lease_token = NULL
  WHERE o.report_id = p_report_id AND o.recipient_slot = p_slot
    AND o.lease_token = p_token AND o.sent_at IS NULL;
  RETURN FOUND;
END;
$$;
REVOKE ALL ON FUNCTION public.koteka_finish_report_alert(uuid,smallint,uuid,boolean,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.koteka_finish_report_alert(uuid,smallint,uuid,boolean,text) TO service_role;

CREATE TABLE public.koteka_terms_acceptances (
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  terms_version text NOT NULL CHECK (terms_version = '2026-12-21-v1'),
  accepted_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, terms_version)
);
ALTER TABLE public.koteka_terms_acceptances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.koteka_terms_acceptances FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.koteka_terms_acceptances TO authenticated;
GRANT INSERT (terms_version) ON public.koteka_terms_acceptances TO authenticated;
GRANT ALL ON public.koteka_terms_acceptances TO service_role;
CREATE POLICY koteka_terms_read_own ON public.koteka_terms_acceptances
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY koteka_terms_accept_own ON public.koteka_terms_acceptances
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));

-- A deletion request is not a deletion confirmation. Only an authorized operator
-- can mark a request processed after removal of all associated account data.
CREATE TABLE public.koteka_account_deletion_requests (
  user_id uuid PRIMARY KEY DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  request_confirmation boolean NOT NULL CHECK (request_confirmation IS TRUE),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','processing')),
  requested_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.koteka_account_deletion_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.koteka_account_deletion_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.koteka_account_deletion_requests TO authenticated;
GRANT INSERT (request_confirmation) ON public.koteka_account_deletion_requests TO authenticated;
GRANT ALL ON public.koteka_account_deletion_requests TO service_role;
CREATE POLICY koteka_delete_request_read_own ON public.koteka_account_deletion_requests
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY koteka_delete_request_create_own ON public.koteka_account_deletion_requests
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
