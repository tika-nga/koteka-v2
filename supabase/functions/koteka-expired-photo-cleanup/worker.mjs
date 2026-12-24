// Dependency-free worker. All file candidates are reserved by the database;
// the caller cannot supply a path. No network request is made in disabled mode.
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const pathPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/[A-Za-z0-9][A-Za-z0-9._-]{0,180}$/;
const originPattern = /^https:\/\/[a-z0-9]+\.supabase\.co$/;
function sameSecret(a, b) {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  if (x.length !== y.length) return false;
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}
function json(value, status = 200) {
  return Response.json(value, { status, headers: { "Cache-Control": "no-store" } });
}
function validClaim(x) {
  return x && typeof x.id === "string" && uuid.test(x.id) &&
    typeof x.token === "string" && uuid.test(x.token) &&
    typeof x.path === "string" && pathPattern.test(x.path);
}
export async function runCleanup(req, cfg, fetcher = fetch) {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (typeof cfg.secret !== "string" || cfg.secret.length < 32)
    return json({ error: "Unavailable" }, 503);
  if (!sameSecret(req.headers.get("x-koteka-worker-secret") ?? "", cfg.secret))
    return json({ error: "Unauthorized" }, 401);
  if (!cfg.enabled) return json({ enabled: false });
  if (!originPattern.test(cfg.origin ?? "") || !cfg.serviceKey)
    return json({ error: "Unavailable" }, 503);

  const headers = {
    Authorization: `Bearer ${cfg.serviceKey}`, apikey: cfg.serviceKey,
    "Content-Type": "application/json",
  };
  async function rpc(name, args) {
    const res = await fetcher(`${cfg.origin}/rest/v1/rpc/${name}`, {
      method: "POST", headers, body: JSON.stringify(args),
      redirect: "error", signal: AbortSignal.timeout(6000),
    });
    if (!res.ok) throw new Error("RPC failed");
    return await res.json();
  }
  let rows;
  try {
    rows = await rpc("koteka_claim_expired_photos", { p_origin: cfg.origin });
    if (!Array.isArray(rows) || rows.length > 5 || !rows.every(validClaim))
      throw new Error("Invalid claim");
  } catch {
    return json({ error: "Unable to claim photos" }, 503);
  }
  let confirmed = 0;
  for (const row of rows) {
    // Exact object endpoint, never bucket deletion. No caller path or redirects.
    const safePath = row.path.split("/").map(encodeURIComponent).join("/");
    try {
      await fetcher(`${cfg.origin}/storage/v1/object/annonces/${safePath}`, {
        method: "DELETE", headers, redirect: "error",
        signal: AbortSignal.timeout(6000),
      });
    } catch {
      // A timeout may happen after a successful deletion. The database
      // verifies the actual metadata; an unknown outcome is not success.
    }
    try {
      if (await rpc("koteka_finish_expired_photo", { p_id: row.id, p_token: row.token }) === true)
        confirmed++;
    } catch {
      // A lease expires and is retried by a later invocation.
    }
  }
  return json({ enabled: true, claimed: rows.length, confirmed, remaining: rows.length - confirmed });
}
