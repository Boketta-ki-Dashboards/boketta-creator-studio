import { test, beforeEach, afterEach } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

const APP_TOKEN = "a".repeat(40);
const realFetch = globalThis.fetch;
let tiktokCalls;

function makeKV() {
  const store = new Map();
  return {
    store,
    async get(key) { return store.has(key) ? store.get(key) : null; },
    async put(key, value, options) { assert.ok(options.expirationTtl >= 60, "KV TTL must be >= 60 s"); store.set(key, value); },
    async delete(key) { store.delete(key); },
  };
}

function env(overrides = {}) {
  return {
    APP_TOKEN,
    STATE_SECRET: "s".repeat(40),
    TIKTOK_CLIENT_KEY: "awtestkey",
    TIKTOK_CLIENT_SECRET: "topsecret",
    TIKTOK_REDIRECT_URI: "https://connect.example.workers.dev/v1/oauth/tiktok/callback",
    HANDOFF: makeKV(),
    ...overrides,
  };
}

function call(e, method, path, { body, token = APP_TOKEN } = {}) {
  const headers = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  return worker.fetch(new Request(`https://connect.example.workers.dev${path}`, { method, headers, body: body ? JSON.stringify(body) : undefined }), e);
}

beforeEach(() => {
  tiktokCalls = [];
  globalThis.fetch = async (url, init) => {
    const params = new URLSearchParams(init.body);
    tiktokCalls.push({ url: String(url), params });
    if (String(url).includes("/oauth/token/")) {
      if (params.get("code") === "bad" || params.get("refresh_token") === "bad") {
        return new Response(JSON.stringify({ error: "invalid_grant", error_description: "Code expired" }), { status: 400 });
      }
      return new Response(JSON.stringify({
        access_token: "act.new", refresh_token: "rft.rotated", expires_in: 7200, refresh_expires_in: 15552000,
        scope: "user.info.basic,user.info.stats", open_id: "open-1", token_type: "Bearer",
      }), { status: 200 });
    }
    return new Response("{}", { status: 200 });
  };
});

afterEach(() => { globalThis.fetch = realFetch; });

async function startAndGetState(e, scope) {
  const response = await call(e, "POST", "/v1/oauth/tiktok/start", { body: scope ? { scope } : {} });
  assert.equal(response.status, 200);
  const { authorize_url } = await response.json();
  return new URL(authorize_url);
}

test("public health reveals nothing, authenticated health reports configuration", async () => {
  const e = env();
  const open = await worker.fetch(new Request("https://x/health"), e);
  assert.deepEqual(await open.json(), { ok: true, service: "boketta-connect" });
  const denied = await call(e, "GET", "/v1/health", { token: "wrong" });
  assert.equal(denied.status, 401);
  const ok = await call(e, "GET", "/v1/health");
  const body = await ok.json();
  assert.equal(body.tiktok_configured, true);
  assert.equal(body.version, "0.3.0");
});

test("short or missing APP_TOKEN disables the API", async () => {
  const response = await call(env({ APP_TOKEN: "short" }), "GET", "/v1/health", { token: "short" });
  assert.equal(response.status, 503);
});

test("start builds the official authorize URL with filtered scopes and signed state", async () => {
  const url = await startAndGetState(env(), "user.info.stats,video.list,evil.scope");
  assert.equal(url.origin + url.pathname, "https://www.tiktok.com/v2/auth/authorize/");
  assert.equal(url.searchParams.get("client_key"), "awtestkey");
  assert.equal(url.searchParams.get("scope"), "user.info.basic,user.info.stats,video.list");
  assert.equal(url.searchParams.get("response_type"), "code");
  assert.equal(url.searchParams.get("disable_auto_auth"), "1");
  assert.match(url.searchParams.get("state"), /^[\w-]+\.[\w-]+$/);
  assert.equal(url.toString().includes("topsecret"), false, "secret must never leave the worker");
});

test("callback exchanges the code once and redeems tokens exactly once", async () => {
  const e = env();
  const state = (await startAndGetState(e)).searchParams.get("state");
  const cb = await worker.fetch(new Request(`https://x/v1/oauth/tiktok/callback?code=good&state=${encodeURIComponent(state)}&scopes=user.info.basic`), e);
  assert.equal(cb.status, 302);
  const location = new URL(cb.headers.get("Location"));
  assert.equal(location.protocol, "creatorstudio:");
  const handoff = location.searchParams.get("handoff");
  assert.match(handoff, /^[0-9a-f]{64}$/);
  assert.equal(tiktokCalls[0].params.get("client_secret"), "topsecret");
  assert.equal(tiktokCalls[0].params.get("grant_type"), "authorization_code");
  assert.equal(tiktokCalls[0].params.get("redirect_uri"), e.TIKTOK_REDIRECT_URI);

  const first = await call(e, "POST", "/v1/oauth/tiktok/handoff", { body: { handoff } });
  assert.equal(first.status, 200);
  const tokens = await first.json();
  assert.equal(tokens.access_token, "act.new");
  assert.equal(tokens.refresh_token, "rft.rotated");
  assert.equal(tokens.issued_at, undefined);
  const second = await call(e, "POST", "/v1/oauth/tiktok/handoff", { body: { handoff } });
  assert.equal(second.status, 410, "handoff is single use");
});

test("callback rejects forged or expired state and forwards TikTok errors to the app", async () => {
  const e = env();
  const forged = await worker.fetch(new Request("https://x/v1/oauth/tiktok/callback?code=good&state=eyJ0IjoxfQ.forged"), e);
  assert.equal(new URL(forged.headers.get("Location")).searchParams.get("error"), "invalid_state");
  assert.equal(tiktokCalls.length, 0);
  const denied = await worker.fetch(new Request("https://x/v1/oauth/tiktok/callback?error=access_denied&error_description=cancel"), e);
  const location = new URL(denied.headers.get("Location"));
  assert.equal(location.searchParams.get("error"), "access_denied");
  const state = (await startAndGetState(e)).searchParams.get("state");
  const bad = await worker.fetch(new Request(`https://x/v1/oauth/tiktok/callback?code=bad&state=${encodeURIComponent(state)}`), e);
  assert.equal(new URL(bad.headers.get("Location")).searchParams.get("error"), "invalid_grant");
});

test("refresh returns the rotated refresh token and maps TikTok errors", async () => {
  const e = env();
  const ok = await call(e, "POST", "/v1/oauth/tiktok/refresh", { body: { refresh_token: "rft.old" } });
  assert.equal(ok.status, 200);
  assert.equal((await ok.json()).refresh_token, "rft.rotated");
  assert.equal(tiktokCalls[0].params.get("grant_type"), "refresh_token");
  const bad = await call(e, "POST", "/v1/oauth/tiktok/refresh", { body: { refresh_token: "bad" } });
  assert.equal(bad.status, 400);
  assert.equal((await bad.json()).error, "invalid_grant");
  const missing = await call(e, "POST", "/v1/oauth/tiktok/refresh", { body: {} });
  assert.equal(missing.status, 400);
});

test("share callback only forwards to the fixed app scheme", async () => {
  const response = await worker.fetch(new Request("https://x/v1/share/tiktok/callback?error_code=0&share_state=20000"), env());
  assert.equal(response.status, 302);
  assert.equal(response.headers.get("Location"), "creatorstudio://share/tiktok?error_code=0&share_state=20000");
});

test("unconfigured TikTok answers 404 instead of pretending to work", async () => {
  const response = await call(env({ TIKTOK_CLIENT_SECRET: "" }), "POST", "/v1/oauth/tiktok/start", { body: {} });
  assert.equal(response.status, 404);
  assert.equal((await response.json()).error, "not_configured");
});
