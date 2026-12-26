import test from "node:test";
import assert from "node:assert/strict";
import { runPush } from "./worker.mjs";
const origin="https://example.supabase.co", secret="b".repeat(64), serviceKey="mock-service-role";
const key=await crypto.subtle.generateKey({name:"RSASSA-PKCS1-v1_5",modulusLength:2048,publicExponent:new Uint8Array([1,0,1]),hash:"SHA-256"},true,["sign","verify"]);
const pem="-----BEGIN PRIVATE KEY-----\n"+btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey("pkcs8",key.privateKey))))+"\n-----END PRIVATE KEY-----";
const serviceAccount=JSON.stringify({type:"service_account",project_id:"fixture-koteka",client_email:"fixture@fixture-koteka.iam.gserviceaccount.com",private_key:pem});
const cfg={origin,serviceKey,enabled:true,serviceAccount};
const row={id:"01000000-0000-0000-0000-000000000001",lease:"01000000-0000-0000-0000-000000000002",token:"fixture-device-only-token",source:"chat"};
const request=(value=secret)=>new Request(origin,{method:"POST",headers:{"x-koteka-worker-secret":value}});
test("no credentials, no network",async()=>{
 const deniedFetch=()=>{throw new Error("unexpected network");};
 assert.equal((await runPush(request(),{...cfg,enabled:false},deniedFetch)).status,503);
 assert.equal((await runPush(request(""),cfg,deniedFetch)).status,401);
 assert.equal((await runPush(request(),{...cfg,serviceAccount:""},deniedFetch)).status,503);
});
test("no queue claims when worker is unauthorized",async()=>{
 let calls=0;
 const r=await runPush(request(),cfg,async(url,opts)=>{
  calls++;assert.ok(url.endsWith("koteka_authorize_push_worker"));assert.notEqual(JSON.parse(opts.body).p_digest,secret);return Response.json(false);
 });
 assert.equal(r.status,401);assert.equal(calls,1);
});
async function scenario({live=true,fcm=Response.json({name:"mock"}),expected="sent"}={}){
 let endpoints=[],outcome;
 const r=await runPush(request(),cfg,async(url,opts)=>{
  endpoints.push(url);
  if(url.endsWith("koteka_authorize_push_worker"))return Response.json(true);
  if(url==="https://oauth2.googleapis.com/token"){
   const jwt=opts.body.get("assertion");const [h,p,sig]=jwt.split(".");
   assert.equal(JSON.parse(Buffer.from(h,"base64url")).alg,"RS256");
   const claims=JSON.parse(Buffer.from(p,"base64url"));
   assert.equal(claims.aud,url);assert.equal(claims.scope,"https://www.googleapis.com/auth/firebase.messaging");
   assert.equal(await crypto.subtle.verify("RSASSA-PKCS1-v1_5",key.publicKey,Buffer.from(sig,"base64url"),new TextEncoder().encode(h+"."+p)),true);
   return Response.json({access_token:"mock-oauth-token"});
  }
  if(url.endsWith("koteka_claim_push_deliveries"))return Response.json([row]);
  if(url.endsWith("koteka_validate_push_delivery"))return Response.json(live);
  if(url==="https://fcm.googleapis.com/v1/projects/fixture-koteka/messages:send"){
   assert.equal(opts.headers.Authorization,"Bearer mock-oauth-token");const message=JSON.parse(opts.body).message;
   assert.equal(message.token,row.token);assert.deepEqual(message.data,{source:"chat"});
   assert.deepEqual(message.notification,{title:"Koteka",body:"Vous avez reçu un nouveau message."});
   return fcm;
  }
  if(url.endsWith("koteka_finish_push_delivery")){outcome=JSON.parse(opts.body).p_outcome;return Response.json(true);}
  throw Error("Unexpected route");
 });
 assert.equal(r.status,200);assert.equal(outcome,expected);
 assert.equal((await r.json()).sent,expected==="sent"?1:0);
 assert.equal(endpoints.some(url=>url.includes("fcm.googleapis.com")),live);
}
test("generic notification without private details",()=>scenario());
test("no delivery to token that changed accounts",()=>scenario({live:false,expected:"skipped"}));
test("explicit unregistered token is retired",()=>scenario({fcm:Response.json({error:{details:[{"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError",errorCode:"UNREGISTERED"}]}},{status:404}),expected:"invalid"}));
test("generic Not Found must not delete device token",()=>scenario({fcm:Response.json({error:{}},{status:404}),expected:"retry"}));
