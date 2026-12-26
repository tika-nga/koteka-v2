import { runScheduledCleanup } from "./worker-auth.mjs";
Deno.serve((req) => runScheduledCleanup(req, {
  origin: Deno.env.get("SUPABASE_URL")?.replace(/\/$/, "") ?? "",
  serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
}));
