import { runCleanup } from "./worker.mjs";
Deno.serve((req) => runCleanup(req, {
  origin: Deno.env.get("SUPABASE_URL")?.replace(/\/$/, "") ?? "",
  serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  secret: Deno.env.get("KOTEKA_PHOTO_CLEANUP_SECRET") ?? "",
  enabled: Deno.env.get("KOTEKA_PHOTO_CLEANUP_ENABLED") === "true",
}));
