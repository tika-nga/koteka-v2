// Vault-backed authentication for the scheduled photo worker. The caller
// never provides a path; only a high-entropy secret generated in Vault.
import { runCleanup } from "./worker.mjs";
const originPattern = /^https:\/\/[a-z0-9]+\.supabase\.co$/;
export async function runScheduledCleanup(req, cfg, fetcher = fetch) {
  const json = (body,status) => Response.json(body,{status,headers:{"Cache-Control":"no-store"}});
  if (req.method !== "POST") return json({error:"Method not allowed"},405);
  const secret=req.headers.get("x-koteka-worker-secret")??"";
  if (!/^[0-9a-f]{64}$/.test(secret)) return json({error:"Unauthorized"},401);
  if (!originPattern.test(cfg.origin??"") || !cfg.serviceKey) return json({error:"Unavailable"},503);
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(secret))),n=>n.toString(16).padStart(2,"0")).join("");
  try {
    const response=await fetcher(cfg.origin+"/rest/v1/rpc/koteka_authorize_photo_worker",{
      method:"POST",headers:{Authorization:"Bearer "+cfg.serviceKey,apikey:cfg.serviceKey,"Content-Type":"application/json"},
      body:JSON.stringify({p_digest:digest}),redirect:"error",signal:AbortSignal.timeout(6000),
    });
    if(!response.ok) return json({error:"Unavailable"},503);
    if(await response.json()!==true) return json({error:"Unauthorized"},401);
  } catch {return json({error:"Unavailable"},503);}
  return runCleanup(req,{...cfg,secret,enabled:true},fetcher);
}
