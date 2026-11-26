// What the "Leader" game servers ask of us (their document: docs.leadercc.com > Technical docking > Server). Pure: the database comes in through `Deps`, so the whole
// protocol is unit-tested without Deno or a network. Every answer is HTTP 200 with { errorCode, message?, data? } (errorCode 0 = success), the shape of their sample server.
//
//   POST .../leader/login         who is this player: { gameId, uid, token, roomId?, sign }                                        -> { uid, nickname, avatar, coin }
//   POST .../leader/update_coin   consume (type 1) / obtain (type 2) game coins, once per orderId                                   -> { coin }
//   POST .../leader/supply_order  an order their server says we missed: only LOGGED, no coin moves (their own advice)              -> { coin }
//
// Signature: sign = md5(<the fields, in their documented order, as text; a missing optional one is ''> + key), lower-case hex. The key never travels. Their document and
// their sample server differ on update_coin / supply_order by ONE field: the sample also puts roomId before the key, the text does not. Both are the same string when roomId
// is empty; when it is not, either form is accepted (each still needs the key, so this opens nothing).
import { createHash } from "node:crypto";

export type Rpc = (fn: string, args: Record<string, unknown>) => Promise<any>;
export interface Deps {
  key: string;
  rpc: Rpc;
  log?: (m: string) => void;
  /** Who is calling (the first address of x-forwarded-for, the user agent): written to the log of a REFUSED call, so a company that says "your API fails" can be shown what arrived. */
  client?: { ip?: string; ua?: string };
}
export interface Reply {
  status: number;
  body: unknown;
}

export const ROUTES = ["login", "update_coin", "supply_order"] as const;
export type Route = (typeof ROUTES)[number];

/** Their error codes (document: "Common error codes"). */
export const ERR = { TIMEOUT: 4000, INSUFFICIENT: 4004, PARAMETER: 4005, TOKEN: 10001, RISK: 10002, REPEAT: 10003, SIGNATURE: 10004 } as const;

export const routeOf = (pathname: string): string => pathname.split("/").filter(Boolean).pop() ?? "";

export const md5 = (s: string): string => createHash("md5").update(s, "utf8").digest("hex");

export function safeEqual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const x = enc.encode(a);
  const y = enc.encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

const isObject = (v: unknown): v is Record<string, any> => typeof v === "object" && v !== null && !Array.isArray(v);
/** A value as the text their signature was built from (JSON number 100 -> "100"; missing -> ""). */
const text = (v: unknown): string => (v === undefined || v === null ? "" : typeof v === "string" ? v : typeof v === "number" || typeof v === "boolean" ? String(v) : "");
const present = (v: unknown): boolean => v !== undefined && v !== null && !(typeof v === "string" && v === "") && (typeof v === "string" || typeof v === "number");

/** The signed fields of each call, in their documented order (roomId last: see the note above), and the ones that must be there. */
const SPEC: Record<Route, { sign: string[]; signNoRoom: string[]; required: string[] }> = {
  login: { sign: ["gameId", "uid", "token", "roomId"], signNoRoom: ["gameId", "uid", "token"], required: ["gameId", "uid", "token", "sign"] },
  update_coin: {
    sign: ["orderId", "gameId", "roundId", "uid", "coin", "type", "rewardType", "token", "winId", "roomId"],
    signNoRoom: ["orderId", "gameId", "roundId", "uid", "coin", "type", "rewardType", "token", "winId"],
    required: ["orderId", "gameId", "roundId", "uid", "coin", "type", "rewardType", "token", "sign"],
  },
  supply_order: {
    sign: ["orderId", "gameId", "roundId", "uid", "coin", "rewardType", "winId", "roomId"],
    signNoRoom: ["orderId", "gameId", "roundId", "uid", "coin", "rewardType", "winId"],
    required: ["orderId", "gameId", "roundId", "uid", "coin", "rewardType", "sign"],
  },
};

/** Their lowercase `roomid` is accepted as `roomId`. */
const normalise = (body: Record<string, any>): Record<string, any> => (body.roomId === undefined && body.roomid !== undefined ? { ...body, roomId: body.roomid } : body);

/** The signatures a request may carry: the sample's (with roomId) and the document's (without). */
export function expectedSigns(route: Route, body: Record<string, any>, key: string): string[] {
  const spec = SPEC[route];
  const withRoom = md5(spec.sign.map((f) => text(body[f])).join("") + key);
  const withoutRoom = md5(spec.signNoRoom.map((f) => text(body[f])).join("") + key);
  return withRoom === withoutRoom ? [withRoom] : [withRoom, withoutRoom];
}

const reply = (errorCode: number, extra: Record<string, unknown> = {}): Reply => ({ status: 200, body: { errorCode, ...extra } });
const refuse = (errorCode: number, message: string, coin?: number): Reply => reply(errorCode, { message, ...(coin === undefined ? {} : { data: { coin } }) });

/** A whole number of coins from a JSON number or digit string; null when it is anything else (a fraction, a negative, too large to be exact). */
export function coinAmount(v: unknown): number | null {
  const n = typeof v === "number" ? v : typeof v === "string" && /^\d{1,16}$/.test(v) ? Number(v) : NaN;
  return Number.isSafeInteger(n) && n >= 0 ? n : null;
}
const smallInt = (v: unknown): number | null => {
  const n = typeof v === "number" ? v : typeof v === "string" && /^-?\d{1,6}$/.test(v) ? Number(v) : NaN;
  return Number.isInteger(n) ? n : null;
};
const str = (v: unknown, max = 200): string => text(v).slice(0, max);

export async function handle(route: string, rawBody: string, deps: Deps): Promise<Reply> {
  if (!(ROUTES as readonly string[]).includes(route)) {
    // a call to a path we do not have (a wrong address in the company's settings, or a route they expect that we never built) leaves a trace too: only the last path part, the address and the
    // user agent, never the body. Capped in the database with the other "_refused" kinds.
    await deps.rpc("leader_log_event", {
      p_kind: "unknown_route_refused",
      p_uid: null,
      p_game_id: null,
      p_order_id: null,
      p_code: ERR.PARAMETER,
      p_payload: { route: route.replace(/[^A-Za-z0-9_.-]/g, "").slice(0, 60), ip: deps.client?.ip ?? null, ua: (deps.client?.ua ?? "").slice(0, 160) },
    }).catch(() => undefined);
    return { status: 404, body: { errorCode: ERR.PARAMETER, message: "unknown route" } };
  }
  const r = route as Route;
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawBody);
  } catch {
    return refuse(ERR.PARAMETER, "the body is not JSON");
  }
  if (!isObject(parsed)) return refuse(ERR.PARAMETER, "the body must be a JSON object");
  const body = normalise(parsed);

  // a call we turn away is logged too (kind "<route>_refused", capped in the database): without it a refused call leaves no trace and "your API does not work" cannot be checked.
  // What is kept: which fields came, the address and the user agent. Never the token, the signature or any value except the game id and the uid.
  const refused = async (code: number, reason: string) => {
    await deps.rpc("leader_log_event", {
      p_kind: `${r}_refused`,
      p_uid: str(body.uid, 40),
      p_game_id: str(body.gameId, 40),
      p_order_id: str(body.orderId, 120) || null,
      p_code: code,
      p_payload: { reason, fields: Object.keys(body).filter((k) => k !== "sign" && k !== "token").slice(0, 30), ip: deps.client?.ip ?? null, ua: (deps.client?.ua ?? "").slice(0, 160) },
    }).catch(() => undefined);
  };
  for (const f of SPEC[r].required) {
    if (!present(body[f])) {
      await refused(ERR.PARAMETER, `missing ${f}`);
      return refuse(ERR.PARAMETER, `Missing required parameter: ${f}`);
    }
  }
  const given = text(body.sign).toLowerCase();
  if (!deps.key || !expectedSigns(r, body, deps.key).some((s) => safeEqual(s, given))) {
    await refused(ERR.SIGNATURE, "signature does not match");
    return refuse(ERR.SIGNATURE, "Signature verification failed");
  }

  // what is logged: never the token or the signature
  const note = (code: number, extra: Record<string, unknown> = {}) =>
    deps.rpc("leader_log_event", {
      p_kind: r,
      p_uid: str(body.uid, 40),
      p_game_id: str(body.gameId, 40),
      p_order_id: str(body.orderId, 120) || null,
      p_code: code,
      p_payload: { roundId: str(body.roundId), coin: text(body.coin), type: text(body.type), rewardType: text(body.rewardType), winId: str(body.winId), roomId: str(body.roomId, 120), ...extra },
    }).catch(() => undefined);

  try {
    switch (r) {
      case "login": {
        const out = await deps.rpc("leader_user_info", { p_uid: str(body.uid, 40), p_token: str(body.token) });
        await note(out.ok ? 0 : out.code);
        if (!out.ok) return refuse(out.code, out.msg);
        return reply(0, { data: { uid: String(out.uid), nickname: String(out.nickname), avatar: String(out.avatar ?? ""), coin: Number(out.coin) } });
      }
      case "update_coin": {
        const coin = coinAmount(body.coin);
        const type = smallInt(body.type);
        const reward = smallInt(body.rewardType);
        if (coin === null || type === null || (type !== 1 && type !== 2) || reward === null) return refuse(ERR.PARAMETER, "parameter error");
        const out = await deps.rpc("leader_apply_coin", {
          p_uid: str(body.uid, 40), p_token: str(body.token), p_order_id: str(body.orderId, 130), p_game_id: str(body.gameId, 50), p_round_id: str(body.roundId),
          p_coin: coin, p_type: type, p_reward_type: reward, p_win_id: str(body.winId), p_room_id: str(body.roomId, 120),
        });
        await note(out.ok ? 0 : out.code, { result: out.msg });
        if (!out.ok) return refuse(out.code, out.msg, out.coin === undefined ? undefined : Number(out.coin));
        return reply(0, { data: { coin: Number(out.coin) } });
      }
      case "supply_order": {
        const coin = coinAmount(body.coin);
        const reward = smallInt(body.rewardType);
        if (coin === null || reward === null) return refuse(ERR.PARAMETER, "parameter error");
        const out = await deps.rpc("leader_supply_order", {
          p_uid: str(body.uid, 40), p_order_id: str(body.orderId, 130), p_game_id: str(body.gameId, 50), p_round_id: str(body.roundId),
          p_coin: coin, p_reward_type: reward, p_win_id: str(body.winId), p_room_id: str(body.roomId, 120),
        });
        await note(out.ok ? 0 : out.code, { result: out.msg, logged_only: true });
        if (!out.ok) return refuse(out.code, out.msg, out.coin === undefined ? undefined : Number(out.coin));
        return reply(0, { data: { coin: Number(out.coin) } });
      }
    }
  } catch (e) {
    deps.log?.(`${r} failed: ${(e as Error).message}`);
    // a database problem is "try again" for them: they retry a failed update_coin (three times) with the same orderId, which is safe
    return refuse(ERR.TIMEOUT, "server busy, please retry");
  }
  return refuse(ERR.PARAMETER, "unknown route");
}
