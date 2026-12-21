import { createClient } from "npm:@supabase/supabase-js@2";

// Server-only scheduled worker. Do not deploy or schedule until sender and
// both recipients are verified and the migration has been tested.
Deno.serve(async (req) => {
  const reply = (status: number, body: Record<string, unknown>) =>
    Response.json(body, { status });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed" });
  const workerSecret = Deno.env.get("KOTEKA_ALERT_WORKER_SECRET");
  if (!workerSecret || req.headers.get("Authorization") !== `Bearer ${workerSecret}`) {
    return reply(401, { error: "Unauthorized" });
  }
  if (Deno.env.get("KOTEKA_ALERT_PROVIDER") !== "resend") {
    return reply(503, { error: "Alert provider inactive" });
  }
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const apiKey = Deno.env.get("RESEND_API_KEY");
  const sender = Deno.env.get("KOTEKA_ALERT_FROM");
  const to = [Deno.env.get("KOTEKA_ALERT_EMAIL_1"), Deno.env.get("KOTEKA_ALERT_EMAIL_2")];
  const valid = (value: string | undefined) => !!value && /^[^\s@,]+@[^\s@,]+\.[^\s@,]+$/.test(value);
  if (!url || !serviceKey || !apiKey || !valid(sender) ||
      !to.every(valid) || to[0]!.toLowerCase() === to[1]!.toLowerCase()) {
    return reply(503, { error: "Alert delivery not configured" });
  }
  const db = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: jobs, error } = await db.rpc("koteka_claim_report_alerts");
  if (error || !Array.isArray(jobs)) return reply(503, { error: "Queue unavailable" });
  let sent = 0;
  let failed = 0;
  for (const job of jobs) {
    let success = false;
    let failure = "delivery_failed";
    try {
      const result = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${apiKey}`,
          "Content-Type": "application/json",
          "Idempotency-Key": `koteka-report/${job.report_id}/${job.recipient_slot}`,
        },
        body: JSON.stringify({
          from: sender,
          to: [to[job.recipient_slot - 1]],
          subject: job.recipient_slot === 2 ? "Koteka — Alerte à traiter" : "Koteka — Nouveau signalement",
          text: job.recipient_slot === 2 ? `Un signalement Koteka est à vérifier.\nConsultez votre boîte principale ou votre espace administrateur sécurisé.\nRéférence : ${job.report_id}` : `Un signalement nécessite votre attention.\n\nRéférence : ${job.report_id}\nType : ${job.target_kind}\nMotif : ${job.reason}\n\nConsultez la table de modération Koteka dans votre espace administrateur sécurisé. Aucun message privé ni identité n’est reproduit dans cet e-mail.`,
        }),
        signal: AbortSignal.timeout(8000),
      });
      success = result.ok;
      if (!success) failure = `provider_http_${result.status}`;
      await result.body?.cancel();
    } catch {
      failure = "provider_unreachable";
    }
    const { data: acknowledged, error: ackError } = await db.rpc("koteka_finish_report_alert", {
      p_report_id: job.report_id,
      p_slot: job.recipient_slot,
      p_token: job.lease_token,
      p_success: success,
      p_error: success ? null : failure,
    });
    if (success && !ackError && acknowledged === true) sent++;
    else failed++;
  }
  return reply(failed ? 503 : 200, { sent, failed });
});
