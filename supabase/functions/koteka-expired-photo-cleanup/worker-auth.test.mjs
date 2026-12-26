import test from "node:test";
import assert from "node:assert/strict";
import { runScheduledCleanup } from "./worker-auth.mjs";
const cfg={origin:"https://example.supabase.co",serviceKey:"fake-server-only"};
const secret="a".repeat(64);
const request=(value)=>new Request(cfg.origin,{method:"POST",headers:{"x-koteka-worker-secret":value}});
test("missing secret fails before service fetch",async()=>{
 const response=await runScheduledCleanup(request(""),cfg,()=>{throw new Error("unexpected fetch")});
 assert.equal(response.status,401);
});
test("denied Vault digest never claims paths",async()=>{
 let calls=0;
 const response=await runScheduledCleanup(request(secret),cfg,async(url,options)=>{
 ++calls;assert.ok(url.endsWith("/koteka_authorize_photo_worker"));const body=JSON.parse(options.body);assert.match(body.p_digest,/^[0-9a-f]{64}$/);assert.notEqual(body.p_digest,secret);return Response.json(false);
 });
 assert.equal(calls,1);assert.equal(response.status,401);
});
test("authorized worker invokes claim and no other endpoint for empty queue",async()=>{
 const visited=[];
 const response=await runScheduledCleanup(request(secret),cfg,async(url)=>{
 visited.push(url);return Response.json(visited.length===1?true:[]);
 });
 assert.equal(response.status,200);assert.equal((await response.json()).claimed,0);assert.deepEqual(visited.map(url=>url.split("/").at(-1)),["koteka_authorize_photo_worker","koteka_claim_expired_photos"]);
});
