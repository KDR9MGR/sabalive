// "Leader" game platform (docs.leadercc.com): their game servers call these three routes. They are SERVER calls signed with a shared key (md5), not signed-in users, so
// this function is deployed with verify_jwt OFF (`supabase functions deploy leader --no-verify-jwt`) and checks everything itself (protocol.ts).
//   POST .../functions/v1/leader/login          get user information
//   POST .../functions/v1/leader/update_coin    update game coins (consume / obtain)
//   POST .../functions/v1/leader/supply_order   supplementary orders (only logged: no coins move)
// Secret (set by the owner, never printed or committed; matched ignoring capitals, see env.ts):
//   LEADER_API_KEY   the key both sides put at the end of the text they md5. Random, at least 16 characters. It never leaves this server except to the game company.
import { createClient } from "@supabase/supabase-js";
import { handle, routeOf } from "./protocol.ts";
import { envValue } from "./env.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const KEY = envValue(Deno.env.toObject(), "LEADER_API_KEY");
const MAX_BODY = 64 * 1024;

const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const admin = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
const rpc = async (fn: string, args: Record<string, unknown>) => {
  const { data, error } = await admin.rpc(fn, args);
  if (error) throw new Error(`${fn}: ${error.message}`);
  return data;
};

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { errorCode: 4005, message: "method not allowed" });
  if (KEY.length < 16) return json(500, { errorCode: 4000, message: "not configured" });   // a missing or short key: never accept anything
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > MAX_BODY) return json(413, { errorCode: 4005, message: "too large" });
  const body = await req.text();
  if (body.length > MAX_BODY) return json(413, { errorCode: 4005, message: "too large" });
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || undefined;
  const reply = await handle(routeOf(new URL(req.url).pathname), body, {
    key: KEY, rpc, log: (m) => console.log(`leader: ${m}`), client: { ip, ua: req.headers.get("user-agent") ?? undefined },
  });
  return json(reply.status, reply.body);
});
