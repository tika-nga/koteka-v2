import { createClient } from "npm:@supabase/supabase-js@2";

// Private pull protocol for a Google Apps Script scheduled trigger. The
// scheduler receives only the data necessary to send and acknowledge alerts.
// Deploy with gateway JWT verification off ONLY after configuring this
// independent, random secret and verifying that unauthorized calls fail.
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const email = /^[^\s@,]+@[^\s@,]+\.[^\s@,]+$/;
const reply = (status: number, body: Record<string, unknown>) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });

async function matches(a: string, b: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const x = new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(a)));
  const y = new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(b)));
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply(405, { error: "Method not allowed" });
  const secret = Deno.env.get("KOTEKA_ALERT_PULL_SECRET");
  const presented = req.headers.get("Authorization");
  if (!secret || secret.length < 32 || !presented ||
      !await matches(presented, "Bearer " + secret)) {
    return reply(401, { error: "Unauthorized" });
  }
  if (Deno.env.get("KOTEKA_ALERT_PROVIDER") !== "gmail") {
    return reply(503, { error: "Alert provider inactive" });
  }
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const recipients = [Deno.env.get("KOTEKA_ALERT_EMAIL_1"), Deno.env.get("KOTEKA_ALERT_EMAIL_2")];
  if (!url || !serviceKey || recipients.some(e => !e || !email.test(e)) ||
      recipients[0]!.toLowerCase() === recipients[1]!.toLowerCase()) {
    return reply(503, { error: "Alert delivery not configured" });
  }
  try {
    const body = await req.json();
    if (!body || typeof body !== "object") return reply(400, { error: "Invalid request" });
    if (body.action === "health") return reply(200, { ok: true, recipients: 2, sender: recipients[0] });
    const db = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    if (body.action === "claim") {
      if (!Number.isInteger(body.limit) || body.limit < 1 || body.limit > 10) {
        return reply(400, { error: "Invalid limit" });
      }
      const { data, error } = await db.rpc("koteka_claim_report_alerts", { p_limit: body.limit });
      if (error || !Array.isArray(data)) return reply(503, { error: "Queue unavailable" });
      return reply(200, {
        jobs: data.map(job => ({
          report_id: job.report_id,
          slot: job.recipient_slot,
          token: job.lease_token,
          recipient: recipients[job.recipient_slot - 1],
          ...(job.recipient_slot === 1 ? { kind: job.target_kind, reason: job.reason } : {}),
        })),
      });
    }
    if (body.action === "finish") {
      if (!uuid.test(String(body.report_id)) || !uuid.test(String(body.token)) ||
          ![1, 2].includes(body.slot) || typeof body.success !== "boolean") {
        return reply(400, { error: "Invalid acknowledgment" });
      }
      const { data, error } = await db.rpc("koteka_finish_report_alert", {
        p_report_id: body.report_id,
        p_slot: body.slot,
        p_token: body.token,
        p_success: body.success,
        p_error: body.success ? null : "mail_send_failed",
      });
      if (error) return reply(503, { error: "Queue unavailable" });
      return data === true ? reply(200, { ok: true }) : reply(409, { error: "Expired claim" });
    }
    return reply(400, { error: "Unknown action" });
  } catch {
    return reply(503, { error: "Alert worker unavailable" });
  }
});
