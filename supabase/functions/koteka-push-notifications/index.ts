import { runPush } from "./worker.mjs";
Deno.serve((request)=>runPush(request,{
 origin:Deno.env.get("SUPABASE_URL")?.replace(/\/$/,"")??"",
 serviceKey:Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??"",
 enabled:Deno.env.get("KOTEKA_PUSH_ENABLED")==="true",
 serviceAccount:Deno.env.get("KOTEKA_FCM_SERVICE_ACCOUNT")??"",
}));
