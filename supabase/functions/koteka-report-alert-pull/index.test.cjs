const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const {stripTypeScriptTypes} = require('node:module');
const source = fs.readFileSync(path.join(__dirname,'index.ts'),'utf8');
const code = stripTypeScriptTypes(source).replace(/^import .*;$/m,'');
const secret='test-secret-'.repeat(4);
const id='11111111-1111-4111-8111-111111111111';
const token='22222222-2222-4222-8222-222222222222';

function harness(provider='gmail'){
  let handler; const calls=[];
  const env = {
    KOTEKA_ALERT_PULL_SECRET:secret,
    KOTEKA_ALERT_PROVIDER:provider,
    SUPABASE_URL:'https://test-project.supabase.co',
    SUPABASE_SERVICE_ROLE_KEY:'fake-service-role-for-test-only',
    KOTEKA_ALERT_EMAIL_1:'first@example.test',KOTEKA_ALERT_EMAIL_2:'second@example.test'
  };
  vm.runInNewContext(code,{
    Deno:{env:{get:k=>env[k]},serve:fn=>{handler=fn;}},
    Response,TextEncoder,crypto,
    createClient:()=>({rpc:async(name,params)=>{
      calls.push({name,params});
      if(name==='koteka_claim_report_alerts')return {data:[{
        report_id:id,recipient_slot:2,lease_token:token,target_kind:'message',reason:'Spam',
        details:'must not leave server',reporter_id:'private-user'
      },{report_id:id,recipient_slot:1,lease_token:token,target_kind:'message',reason:'Spam',details:'private'}],error:null};
      return {data:true,error:null};
    }})
  });
  const call=(body,auth=secret)=>handler(new Request('https://test.invalid',{
    method:'POST',headers:{Authorization:'Bearer '+auth,'Content-Type':'application/json'},
    body:JSON.stringify(body)}));
  return {call,calls};
}
test('rejects invalid credential before reaching the database',async()=>{
  const h=harness();const r=await h.call({action:'claim',limit:1},'bad');
  assert.equal(r.status,401); assert.equal(h.calls.length,0);
});
test('inactive provider cannot claim jobs',async()=>{
  const h=harness('resend');const r=await h.call({action:'claim',limit:1});
  assert.equal(r.status,503); assert.equal(h.calls.length,0);
});
test('claim restricts limit and never returns report details or identities',async()=>{
  const h=harness();assert.equal((await h.call({action:'claim',limit:99})).status,400);
  const r=await h.call({action:'claim',limit:2});assert.equal(r.status,200);
  const body=await r.json();assert.equal(h.calls[0].params.p_limit,2);
  assert.equal(body.jobs[0].recipient,'second@example.test');
  assert.equal(body.jobs[0].details,undefined);assert.equal(body.jobs[0].reporter_id,undefined);
  assert.equal(body.jobs[0].reason,undefined);assert.equal(body.jobs[0].kind,undefined);
  assert.equal(body.jobs[1].recipient,'first@example.test');assert.equal(body.jobs[1].reason,'Spam');
  assert.equal(body.jobs[1].kind,'message');assert.equal(body.jobs[1].details,undefined);
});
test('acknowledgment validates lease token and slot',async()=>{
  const h=harness();assert.equal((await h.call({action:'finish',report_id:id,slot:3,token,success:true})).status,400);
  const r=await h.call({action:'finish',report_id:id,slot:1,token,success:false});
  assert.equal(r.status,200);assert.equal(h.calls[0].params.p_error,'mail_send_failed');
});

test('authenticated health returns the expected sender without claiming',async()=>{
  const h=harness();const r=await h.call({action:'health'});
  assert.equal(r.status,200);assert.deepEqual(await r.json(),{ok:true,recipients:2,sender:'first@example.test'});
  assert.equal(h.calls.length,0);
});
