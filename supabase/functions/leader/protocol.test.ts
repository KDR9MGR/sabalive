import { test } from "node:test";
import assert from "node:assert/strict";
import { coinAmount, ERR, expectedSigns, handle, md5, routeOf } from "./protocol.ts";

const KEY = "test-key-0123456789";

type Call = { fn: string; args: Record<string, unknown> };
function fakeRpc(answers: Record<string, any>) {
  const calls: Call[] = [];
  const rpc = async (fn: string, args: Record<string, unknown>) => {
    calls.push({ fn, args });
    if (fn === "leader_log_event") return null;
    const a = answers[fn];
    if (a instanceof Error) throw a;
    return typeof a === "function" ? a(args) : a;
  };
  return { rpc, calls, money: () => calls.filter((c) => c.fn !== "leader_log_event") };
}
const sign = (fields: unknown[], key = KEY) => md5(fields.map((f) => (f === undefined || f === null ? "" : String(f))).join("") + key);

const loginBody = (over: Record<string, unknown> = {}) => {
  const b: Record<string, unknown> = { gameId: "101", uid: "10001", token: "ABCD123", roomId: "100000", ...over };
  b.sign = over.sign ?? sign([b.gameId, b.uid, b.token, b.roomId]);
  return b;
};
const coinBody = (over: Record<string, unknown> = {}) => {
  const b: Record<string, unknown> = { orderId: "o-1", gameId: "101", roundId: "r-1", uid: "10001", coin: 100, type: 1, rewardType: 2, token: "ABCD123", winId: "", ...over };
  b.sign = over.sign ?? sign([b.orderId, b.gameId, b.roundId, b.uid, b.coin, b.type, b.rewardType, b.token, b.winId, b.roomId]);
  return b;
};
const supplyBody = (over: Record<string, unknown> = {}) => {
  const b: Record<string, unknown> = { orderId: "s-1", gameId: "101", roundId: "r-9", uid: "10001", coin: 50, rewardType: 2, winId: "", ...over };
  b.sign = over.sign ?? sign([b.orderId, b.gameId, b.roundId, b.uid, b.coin, b.rewardType, b.winId, b.roomId]);
  return b;
};
const run = (route: string, body: unknown, rpc: any) => handle(route, typeof body === "string" ? body : JSON.stringify(body), { key: KEY, rpc });

test("routes come from the last path segment", () => {
  assert.equal(routeOf("/functions/v1/leader/update_coin"), "update_coin");
  assert.equal(routeOf("/leader/login/"), "login");
});

test("the documented signature example: md5(gameId + uid + token + roomId + key)", () => {
  assert.equal(md5("101" + "10001" + "ABCD123" + "100000" + KEY), (expectedSigns("login", { gameId: "101", uid: "10001", token: "ABCD123", roomId: "100000" }, KEY))[0]);
});

test("login: a correct signature answers with the player's name, picture and coins", async () => {
  const f = fakeRpc({ leader_user_info: { ok: true, code: 0, uid: "10001", nickname: "lucky", avatar: "https://x.test/a.png", coin: 10000 } });
  const r = await run("login", loginBody(), f.rpc);
  assert.deepEqual(r.body, { errorCode: 0, data: { uid: "10001", nickname: "lucky", avatar: "https://x.test/a.png", coin: 10000 } });
  assert.deepEqual(f.money()[0].args, { p_uid: "10001", p_token: "ABCD123" });
});

test("login without a roomId signs without it", async () => {
  const f = fakeRpc({ leader_user_info: { ok: true, code: 0, uid: "10001", nickname: "n", avatar: "", coin: 1 } });
  const b: Record<string, unknown> = { gameId: "101", uid: "10001", token: "T" };
  b.sign = sign(["101", "10001", "T"]);
  assert.equal((await run("login", b, f.rpc)).body.errorCode, 0);
});

test("a wrong signature is 10004 and nothing reaches the database", async () => {
  const f = fakeRpc({});
  const r = await run("update_coin", coinBody({ sign: "0".repeat(32) }), f.rpc);
  assert.equal((r.body as any).errorCode, ERR.SIGNATURE);
  assert.equal(f.money().length, 0); // only the log of the refusal may be written, nothing that reads or moves data
});

test("a body changed after signing is refused (the amount is part of the signature)", async () => {
  const f = fakeRpc({});
  const b = coinBody();
  b.coin = 999999;
  assert.equal(((await run("update_coin", b, f.rpc)).body as any).errorCode, ERR.SIGNATURE);
  assert.equal(f.money().length, 0); // only the log of the refusal may be written, nothing that reads or moves data
});

test("the signature is case-insensitive hex", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 9900 } });
  const b = coinBody();
  b.sign = String(b.sign).toUpperCase();
  assert.equal(((await run("update_coin", b, f.rpc)).body as any).errorCode, 0);
});

test("the key itself is never accepted in place of a signature", async () => {
  const f = fakeRpc({});
  assert.equal(((await run("login", loginBody({ sign: KEY }), f.rpc)).body as any).errorCode, ERR.SIGNATURE);
});

test("no key configured: nothing is accepted, not even a matching empty-key signature", async () => {
  const f = fakeRpc({});
  const b = { gameId: "101", uid: "10001", token: "T", sign: md5("10110001T") };
  const r = await handle("login", JSON.stringify(b), { key: "", rpc: f.rpc });
  assert.equal((r.body as any).errorCode, ERR.SIGNATURE);
  assert.equal(f.money().length, 0); // only the log of the refusal may be written, nothing that reads or moves data
});

test("missing required parameters are 4005 and name the field", async () => {
  const f = fakeRpc({});
  for (const field of ["orderId", "gameId", "roundId", "uid", "coin", "type", "rewardType", "token", "sign"]) {
    const b = coinBody();
    delete b[field];
    const r = await run("update_coin", b, f.rpc);
    assert.equal((r.body as any).errorCode, ERR.PARAMETER, field);
    assert.match((r.body as any).message, new RegExp(field));
  }
  assert.equal(f.money().length, 0); // only the log of the refusal may be written, nothing that reads or moves data
});

test("winId and roomId are optional", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 5 } });
  const b: Record<string, unknown> = { orderId: "o", gameId: "1", roundId: "r", uid: "10001", coin: 5, type: 2, rewardType: 2, token: "T" };
  b.sign = sign([b.orderId, b.gameId, b.roundId, b.uid, b.coin, b.type, b.rewardType, b.token]);
  assert.equal(((await run("update_coin", b, f.rpc)).body as any).errorCode, 0);
});

test("both signature forms are accepted when a roomId is sent (the document's and the sample's)", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 5 } });
  const base = { orderId: "o", gameId: "1", roundId: "r", uid: "10001", coin: 5, type: 1, rewardType: 2, token: "T", winId: "w", roomId: "R9" };
  const docForm = sign([base.orderId, base.gameId, base.roundId, base.uid, base.coin, base.type, base.rewardType, base.token, base.winId]);
  const sampleForm = sign([base.orderId, base.gameId, base.roundId, base.uid, base.coin, base.type, base.rewardType, base.token, base.winId, base.roomId]);
  assert.notEqual(docForm, sampleForm);
  assert.equal(((await run("update_coin", { ...base, sign: docForm }, f.rpc)).body as any).errorCode, 0);
  assert.equal(((await run("update_coin", { ...base, sign: sampleForm }, f.rpc)).body as any).errorCode, 0);
});

test("a lower-case roomid is read as roomId", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 5 } });
  const base: Record<string, unknown> = { orderId: "o", gameId: "1", roundId: "r", uid: "10001", coin: 5, type: 1, rewardType: 2, token: "T", winId: "", roomid: "R9" };
  base.sign = sign([base.orderId, base.gameId, base.roundId, base.uid, base.coin, base.type, base.rewardType, base.token, base.winId, "R9"]);
  await run("update_coin", base, f.rpc);
  assert.equal(f.money()[0].args.p_room_id, "R9");
});

test("update_coin passes exactly what was signed to the database", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 9900 } });
  const r = await run("update_coin", coinBody({ roomId: undefined }), f.rpc);
  assert.deepEqual(r.body, { errorCode: 0, data: { coin: 9900 } });
  assert.deepEqual(f.money()[0].args, {
    p_uid: "10001", p_token: "ABCD123", p_order_id: "o-1", p_game_id: "101", p_round_id: "r-1", p_coin: 100, p_type: 1, p_reward_type: 2, p_win_id: "", p_room_id: "",
  });
});

test("numbers sent as text are understood (and signed as text)", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 5 } });
  const r = await run("update_coin", coinBody({ coin: "100", type: "2", rewardType: "2" }), f.rpc);
  assert.equal((r.body as any).errorCode, 0);
  assert.equal(f.money()[0].args.p_coin, 100);
  assert.equal(f.money()[0].args.p_type, 2);
});

test("a repeated order is 10003 with the balance (their sample answers the same)", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: false, code: 10003, msg: "repeat order", coin: 9900, repeat: true } });
  const r = await run("update_coin", coinBody(), f.rpc);
  assert.deepEqual(r.body, { errorCode: ERR.REPEAT, message: "repeat order", data: { coin: 9900 } });
});

test("not enough coins is 4004", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: false, code: 4004, msg: "insufficient balance", coin: 10 } });
  assert.equal(((await run("update_coin", coinBody(), f.rpc)).body as any).errorCode, ERR.INSUFFICIENT);
});

test("a token that is wrong or expired is 10001", async () => {
  const f = fakeRpc({ leader_user_info: { ok: false, code: 10001, msg: "token expired" } });
  assert.equal(((await run("login", loginBody(), f.rpc)).body as any).errorCode, ERR.TOKEN);
});

test("amounts that are not whole non-negative numbers are refused before the database", async () => {
  const f = fakeRpc({});
  for (const coin of [-5, 1.5, "abc", 1e21, "99999999999999999"]) {
    assert.equal(((await run("update_coin", coinBody({ coin }), f.rpc)).body as any).errorCode, ERR.PARAMETER, String(coin));
  }
  assert.equal(((await run("update_coin", coinBody({ type: 3 }), f.rpc)).body as any).errorCode, ERR.PARAMETER);
  assert.equal(f.money().length, 0);
});

test("coinAmount", () => {
  assert.equal(coinAmount(0), 0);
  assert.equal(coinAmount("250"), 250);
  assert.equal(coinAmount(-1), null);
  assert.equal(coinAmount(2.5), null);
  assert.equal(coinAmount(Number.MAX_SAFE_INTEGER + 2), null);
});

test("supply_order only logs: it calls leader_supply_order and nothing that moves coins", async () => {
  const f = fakeRpc({ leader_supply_order: { ok: true, code: 0, msg: "success", coin: 9900 } });
  const r = await run("supply_order", supplyBody(), f.rpc);
  assert.deepEqual(r.body, { errorCode: 0, data: { coin: 9900 } });
  assert.deepEqual(f.money().map((c) => c.fn), ["leader_supply_order"]);
});

test("supply_order has no token and needs none", async () => {
  const f = fakeRpc({ leader_supply_order: { ok: true, code: 0, msg: "success", coin: 1 } });
  const b = supplyBody();
  assert.equal("token" in b, false);
  assert.equal(((await run("supply_order", b, f.rpc)).body as any).errorCode, 0);
});

test("a repeated supply order is 10003", async () => {
  const f = fakeRpc({ leader_supply_order: { ok: false, code: 10003, msg: "repeat order", coin: 1, repeat: true } });
  assert.equal(((await run("supply_order", supplyBody(), f.rpc)).body as any).errorCode, ERR.REPEAT);
});

test("the log never holds the token or the signature", async () => {
  const f = fakeRpc({ leader_apply_coin: { ok: true, code: 0, msg: "success", coin: 1 } });
  await run("update_coin", coinBody(), f.rpc);
  const logged = JSON.stringify(f.calls.filter((c) => c.fn === "leader_log_event"));
  assert.ok(logged.includes("o-1"));
  assert.equal(logged.includes("ABCD123"), false);
  assert.equal(logged.includes(String(coinBody().sign)), false);
});

test("a database failure is 4000 (try again), never a success and never the error text", async () => {
  const f = fakeRpc({ leader_apply_coin: new Error("connection refused 10.0.0.1 secret") });
  const r = await run("update_coin", coinBody(), f.rpc);
  assert.equal((r.body as any).errorCode, ERR.TIMEOUT);
  assert.equal(JSON.stringify(r.body).includes("secret"), false);
});

test("a failing log write never breaks the answer", async () => {
  const calls: string[] = [];
  const rpc = async (fn: string) => {
    calls.push(fn);
    if (fn === "leader_log_event") throw new Error("log table full");
    return { ok: true, code: 0, msg: "success", coin: 7 };
  };
  assert.deepEqual((await run("update_coin", coinBody(), rpc)).body, { errorCode: 0, data: { coin: 7 } });
});

test("bad bodies: not JSON, not an object, unknown route", async () => {
  const f = fakeRpc({});
  assert.equal(((await run("login", "not json", f.rpc)).body as any).errorCode, ERR.PARAMETER);
  assert.equal(((await run("login", "[1,2]", f.rpc)).body as any).errorCode, ERR.PARAMETER);
  assert.equal((await run("get_secret", {}, f.rpc)).status, 404);
  // only the unknown route leaves a log line (the other two never reach the database)
  assert.deepEqual(f.calls.map((c) => c.fn), ["leader_log_event"]);
  assert.equal(f.money().length, 0);
});

test("an unknown route is logged (unknown_route_refused) with its last path part, never the body", async () => {
  const f = fakeRpc({});
  const r = await handle("join_room", JSON.stringify({ uid: "10056", token: "ABCD123", sign: "x" }), { key: KEY, rpc: f.rpc, client: { ip: "203.0.113.9", ua: "LeaderGameServer/1.0" } });
  assert.equal(r.status, 404);
  const ev = f.calls.find((c) => c.fn === "leader_log_event");
  assert.ok(ev, "the call was logged");
  assert.equal(ev!.args.p_kind, "unknown_route_refused");
  const payload = JSON.stringify(ev!.args.p_payload);
  assert.ok(payload.includes("join_room") && payload.includes("203.0.113.9"));
  assert.equal(payload.includes("ABCD123"), false, "not the token");
  assert.equal(f.money().length, 0);
});

test("a refused call is logged (route_refused) with the fields that came, the address and the user agent, never the token, the signature or a value", async () => {
  const f = fakeRpc({});
  const b = coinBody({ sign: "0".repeat(32) });
  await handle("update_coin", JSON.stringify(b), { key: KEY, rpc: f.rpc, client: { ip: "203.0.113.9", ua: "LeaderGameServer/1.0" } });
  const ev = f.calls.find((c) => c.fn === "leader_log_event");
  assert.ok(ev, "the refusal was logged");
  assert.equal(ev!.args.p_kind, "update_coin_refused");
  assert.equal(ev!.args.p_code, ERR.SIGNATURE);
  const payload = JSON.stringify(ev!.args.p_payload);
  assert.ok(payload.includes("203.0.113.9") && payload.includes("LeaderGameServer"));
  assert.ok(payload.includes("orderId") && payload.includes("coin"), "the field NAMES that came");
  assert.equal(payload.includes("ABCD123"), false, "not the token");
  assert.equal(payload.includes("0".repeat(32)), false, "not the signature");
  assert.equal(f.money().length, 0, "nothing else reached the database");
});

test("a missing field is logged as refused with the name of the field", async () => {
  const f = fakeRpc({});
  const b = coinBody();
  delete b.uid;
  await run("update_coin", b, f.rpc);
  const ev = f.calls.find((c) => c.fn === "leader_log_event");
  assert.equal(ev!.args.p_kind, "update_coin_refused");
  assert.equal(ev!.args.p_code, ERR.PARAMETER);
  assert.match(JSON.stringify(ev!.args.p_payload), /missing uid/);
});

test("a failing refusal log never changes the answer", async () => {
  const rpc = async () => { throw new Error("log table full"); };
  const r = await handle("login", JSON.stringify(loginBody({ sign: "0".repeat(32) })), { key: KEY, rpc });
  assert.equal((r.body as any).errorCode, ERR.SIGNATURE);
});
