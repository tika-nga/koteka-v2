import test from "node:test";
import assert from "node:assert/strict";
import { runCleanup } from "./worker.mjs";

const origin = "https://fixture.supabase.co";
const secret = "fixture-secret-only-for-test-123456";
const cfg = { origin, serviceKey: "fixture-service-key", secret, enabled: true };
const id = "11111111-1111-4111-8111-111111111111";
const token = "22222222-2222-4222-8222-222222222222";
const path = "33333333-3333-4333-8333-333333333333/123_0.jpg";
function req(key = secret, method = "POST") {
  return new Request("https://worker.invalid", { method, headers: { "x-koteka-worker-secret": key } });
}
function never() { throw new Error("Unexpected network request"); }

test("wrong credentials, wrong method and disabled mode never contact Storage", async () => {
  let calls = 0;
  const fake = () => { calls++; return never(); };
  assert.equal((await runCleanup(req("wrong"), cfg, fake)).status, 401);
  assert.equal((await runCleanup(req(secret, "GET"), cfg, fake)).status, 405);
  const disabled = await runCleanup(req(), { ...cfg, enabled: false }, fake);
  assert.deepEqual(await disabled.json(), { enabled: false });
  assert.equal(calls, 0);
});

test("only one exact reserved object path is deleted, then metadata is checked", async () => {
  const calls = [];
  const fake = async (url, opts) => {
    calls.push([url, opts.method]);
    assert.equal(opts.redirect, "error");
    assert.equal(opts.headers.Authorization, "Bearer fixture-service-key");
    assert.equal(opts.headers["x-koteka-worker-secret"], undefined);
    if (url.endsWith("/koteka_claim_expired_photos")) {
      assert.deepEqual(JSON.parse(opts.body), { p_origin: origin });
      return Response.json([{ id, token, path }]);
    }
    if (opts.method === "DELETE") {
      assert.equal(url, origin + "/storage/v1/object/annonces");
      assert.deepEqual(JSON.parse(opts.body), { prefixes: [path] });
      return new Response(null, { status: 204 });
    }
    assert.ok(url.endsWith("/koteka_finish_expired_photo"));
    assert.deepEqual(JSON.parse(opts.body), { p_id: id, p_token: token });
    return Response.json(true);
  };
  const res = await runCleanup(req(), cfg, fake);
  assert.deepEqual(await res.json(), { enabled: true, claimed: 1, confirmed: 1, remaining: 0 });
  assert.equal(calls.length, 3);
});

test("malformed claim fails closed without object deletion", async () => {
  let calls = 0;
  const res = await runCleanup(req(), cfg, async () => {
    calls++;
    return Response.json([{ id,token,path: "../avatars/other.jpg" }]);
  });
  assert.equal(res.status, 503);
  assert.equal(calls, 1);
});

test("a timeout or unsuccessful response is never treated as proof of deletion", async () => {
  let finishCalls = 0;
  const res = await runCleanup(req(), cfg, async (url, opts) => {
    if (url.endsWith("/koteka_claim_expired_photos"))
      return Response.json([{ id, token, path }]);
    if (opts.method === "DELETE") throw new Error("timeout");
    finishCalls++;
    return Response.json(false);
  });
  assert.deepEqual(await res.json(), { enabled: true, claimed: 1, confirmed: 0, remaining: 1 });
  assert.equal(finishCalls, 1);
});
