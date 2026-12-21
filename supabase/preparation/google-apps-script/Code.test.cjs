const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const code = fs.readFileSync(path.join(__dirname, 'Code.gs'), 'utf8');
const jobs = [
  {report_id:'example-report',slot:1,token:'token-one',recipient:'first@example.test',kind:'annonce',reason:'Spam'},
  {report_id:'example-report',slot:2,token:'token-two',recipient:'second@example.test',kind:'annonce',reason:'Spam'}
];

function harness({quota=100, failRecipient='', failAckSlot=0, account='first@example.test'}={}) {
  const values = {
    KOTEKA_ALERT_PULL_URL:'https://test-project.supabase.co/functions/v1/koteka-report-alert-pull',
    KOTEKA_ALERT_PULL_SECRET:'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
  };
  const sent = [], requests = [], pending = [...jobs];
  const props = {
    getProperty:k=>values[k]??null,
    getProperties:()=>({...values}),
    setProperty:(k,v)=>{values[k]=v;},
    deleteProperty:k=>{delete values[k];}
  };
  const context = {
    Session:{getEffectiveUser:()=>({getEmail:()=>account})},
    PropertiesService:{getScriptProperties:()=>props},
    LockService:{getScriptLock:()=>({tryLock:()=>true,releaseLock:()=>{}})},
    MailApp:{
      getRemainingDailyQuota:()=>quota,
      sendEmail:message=>{
        if(message.to===failRecipient) throw new Error('test failure');
        sent.push(message);
      }
    },
    UrlFetchApp:{fetch:(url,opts)=>{
      const body=JSON.parse(opts.payload); requests.push(body);
      assert.equal(opts.followRedirects,false);
      assert.match(opts.headers.Authorization,/^Bearer /);
      let status=200, data={ok:true};
      if(body.action==='health') data={ok:true,recipients:2,sender:'first@example.test'};
      if(body.action==='claim') data={jobs:pending.slice(0,body.limit)};
      if(body.action==='finish'){
        if(body.slot===failAckSlot){status=503; failAckSlot=0;}
        else if(body.success) {
          const index=pending.findIndex(x=>x.slot===body.slot);
          if(index>=0) pending.splice(index,1);
        }
      }
      return {getResponseCode:()=>status,getContentText:()=>JSON.stringify(data)};
    }},
    console:{info:()=>{}}
  };
  vm.createContext(context);
  vm.runInContext(code,context);
  return {context,sent,requests,pending};
}
test('health does not send any email',()=>{
  const h=harness();
  h.context.checkKotekaConnection();
  assert.equal(h.sent.length,0);
  assert.equal(h.requests.length,1);
});
test('both recipients receive separate messages and acknowledgments',()=>{
  const h=harness();
  h.context.runKotekaAlerts();
  assert.deepEqual(h.sent.map(x=>x.to),jobs.map(x=>x.recipient));
  assert.equal(h.pending.length,0);
  assert.ok(h.sent.every(x=>x.body.includes('example-report')));
  assert.match(h.sent[0].body,/Motif : Spam/);
  assert.match(h.sent[0].body,/Type : annonce/);
  assert.doesNotMatch(h.sent[1].body,/Spam|annonce|Motif :|Type :/);
  assert.notEqual(h.sent[0].subject,h.sent[1].subject);
});
test('zero daily quota leaves the queue untouched',()=>{
  const h=harness({quota:0});
  h.context.runKotekaAlerts();
  assert.equal(h.requests.length,0);
  assert.equal(h.sent.length,0);
});
test('one failed email does not prevent the second recipient',()=>{
  const h=harness({failRecipient:jobs[0].recipient});
  h.context.runKotekaAlerts();
  assert.deepEqual(h.sent.map(x=>x.to),[jobs[1].recipient]);
  assert.equal(h.pending.length,1);
  assert.ok(h.requests.some(x=>x.action==='finish'&&x.slot===1&&x.success===false));
});
test('failed acknowledgment does not send the same message again',()=>{
  const h=harness({failAckSlot:1});
  h.context.runKotekaAlerts();
  assert.equal(h.sent.length,2);
  assert.equal(h.pending.length,1);
  h.context.runKotekaAlerts();
  assert.equal(h.sent.length,2);
  assert.equal(h.pending.length,0);
});

test('wrong or unavailable Google identity blocks delivery before claiming',()=>{
  for(const account of ['other@example.test','']){
    const h=harness({account});
    assert.throws(()=>h.context.checkKotekaConnection(),/compte principal/);
    assert.throws(()=>h.context.runKotekaAlerts(),/compte principal/);
    assert.equal(h.sent.length,0);
    assert.ok(h.requests.every(x=>x.action==='health'));
    assert.equal(h.pending.length,2);
  }
});
