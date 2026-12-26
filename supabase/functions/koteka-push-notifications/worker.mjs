// FCM HTTP v1 sender, disabled without a dedicated Vault secret and server credentials.
const originRe=/^https:\/\/[a-z0-9]+\.supabase\.co$/;
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const oauthUrl="https://oauth2.googleapis.com/token";
const scope="https://www.googleapis.com/auth/firebase.messaging";
const enc=new TextEncoder();
function json(value,status=200){return Response.json(value,{status,headers:{"Cache-Control":"no-store"}});}
function b64url(bytes){return btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/=+$/,"").replace(/\+/g,"-").replace(/\//g,"_");}
const encodeJson=(o)=>b64url(enc.encode(JSON.stringify(o)));
function validAccount(a) {
 return a && a.type==="service_account" && /^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(a.project_id)
  && typeof a.client_email==="string" && /^[^\s@]+@[^\s@]+\.gserviceaccount\.com$/.test(a.client_email)
  && typeof a.private_key==="string" && a.private_key.startsWith("-----BEGIN PRIVATE KEY-----");
}
async function accessToken(a,fetcher){
 const t=Math.floor(Date.now()/1000);
 const pkcs8=a.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g,"");
 const key=await crypto.subtle.importKey("pkcs8",Uint8Array.from(atob(pkcs8),c=>c.charCodeAt(0)),{name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"},false,["sign"]);
 const unsigned=encodeJson({alg:"RS256",typ:"JWT"})+"."+encodeJson({iss:a.client_email,scope,aud:oauthUrl,iat:t,exp:t+600});
 const signature=await crypto.subtle.sign("RSASSA-PKCS1-v1_5",key,enc.encode(unsigned));
 const response=await fetcher(oauthUrl,{method:"POST",headers:{"Content-Type":"application/x-www-form-urlencoded"},body:new URLSearchParams({grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion:unsigned+"."+b64url(signature)}),redirect:"error",signal:AbortSignal.timeout(6000)});
 if(!response.ok)throw new Error("OAuth unavailable");
 const token=(await response.json()).access_token;
 if(typeof token!=="string"||token.length<10||token.length>8192)throw new Error("OAuth invalid");
 return token;
}
function validClaim(x){return x && uuid.test(x.id??"") && uuid.test(x.lease??"") && typeof x.token==="string" && x.token.length>=20 && x.token.length<=4096 && !/\s/.test(x.token) && ["chat","relay"].includes(x.source);}
function payload(row){
 return {message:{token:row.token,notification:{title:"Koteka",body:row.source==="chat"?"Vous avez reçu un nouveau message.":"Vous avez une nouvelle alerte de rendez-vous."},data:{source:row.source},android:{priority:"high",ttl:"600s",collapse_key:row.source,notification:{channel_id:"koteka_alerts"}}}};
}
async function send(row,a,token,fetcher){
 try{
  const result=await fetcher("https://fcm.googleapis.com/v1/projects/"+a.project_id+"/messages:send",{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify(payload(row)),redirect:"error",signal:AbortSignal.timeout(6000)});
  if(result.ok)return "sent";
  // A 404 alone may indicate a wrong project. Invalidate only explicit FCM UNREGISTERED.
  if(result.status===404){try{const e=await result.json();if(e.error?.details?.some(d=>d["@type"]==="type.googleapis.com/google.firebase.fcm.v1.FcmError"&&d.errorCode==="UNREGISTERED"))return "invalid";}catch{}}
  return result.status===400?"failed":"retry";
 }catch{return "retry";}
}
export async function runPush(req,cfg,fetcher=fetch){
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 const secret=req.headers.get("x-koteka-worker-secret")??"";
 if(!/^[0-9a-f]{64}$/.test(secret))return json({error:"Unauthorized"},401);
 if(!originRe.test(cfg.origin??"")||!cfg.serviceKey||!cfg.enabled)return json({error:"Unavailable"},503);
 let account;
 try{account=JSON.parse(cfg.serviceAccount??"");if(!validAccount(account))throw new Error("Account unavailable");}catch{return json({error:"Unavailable"},503);}
 async function rpc(name,args){
  const res=await fetcher(cfg.origin+"/rest/v1/rpc/"+name,{method:"POST",headers:{Authorization:"Bearer "+cfg.serviceKey,apikey:cfg.serviceKey,"Content-Type":"application/json"},body:JSON.stringify(args),redirect:"error",signal:AbortSignal.timeout(6000)});
  if(!res.ok)throw new Error("RPC unavailable");return res.json();
 }
 let rows,access;
 try{
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",enc.encode(secret))),n=>n.toString(16).padStart(2,"0")).join("");
  if(await rpc("koteka_authorize_push_worker",{p_digest:digest})!==true)return json({error:"Unauthorized"},401);
  access=await accessToken(account,fetcher);
  rows=await rpc("koteka_claim_push_deliveries",{});
  if(!Array.isArray(rows)||rows.length>5||!rows.every(validClaim))throw new Error("Invalid claim");
 }catch{return json({error:"Unavailable"},503);}
 let sent=0,finished=0;
 for(const row of rows){
  try{
   const lease={p_id:row.id,p_lease:row.lease};
   const live=await rpc("koteka_validate_push_delivery",lease);
   const outcome=live===true?await send(row,account,access,fetcher):"skipped";
   if(await rpc("koteka_finish_push_delivery",{...lease,p_outcome:outcome})===true){finished++;if(outcome==="sent")sent++;}
  }catch{/* Leave the bounded lease to expire. Never log credentials, device IDs or message content. */}
 }
 return json({claimed:rows.length,finished,sent});
}
