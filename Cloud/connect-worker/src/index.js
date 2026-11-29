// Boketta Connect – a tiny, private OAuth broker for Creator Studio (Cloudflare Worker).
//
// Why it exists: TikTok's token endpoint needs the client secret, which must never ship
// inside the iOS app or this public repository. The worker keeps the secret, exchanges
// the login code once and hands the tokens to the app through a one-time code (KV, 120 s).
// The app then talks to TikTok's Display API directly with its own access token.
//
// Endpoints (paths are identical to the optional Mac media service):
//   GET  /health                          public liveness probe (no details)
//   GET  /v1/health                       app token required – configuration status
//   POST /v1/oauth/tiktok/start           app token – returns the official TikTok login URL
//   GET  /v1/oauth/tiktok/callback        TikTok redirects the browser here (registered redirect URI)
//   POST /v1/oauth/tiktok/handoff         app token – redeem the one-time code for tokens
//   POST /v1/oauth/tiktok/refresh         app token – refresh an access token (TikTok rotates refresh tokens)
//   POST /v1/oauth/tiktok/revoke          app token – revoke a token
//   GET  /v1/share/tiktok/callback        Share Kit return URL → forwards to creatorstudio://share/tiktok
//
// Secrets (wrangler secret put …): TIKTOK_CLIENT_SECRET, APP_TOKEN, STATE_SECRET
// Vars (wrangler.toml): TIKTOK_CLIENT_KEY, TIKTOK_REDIRECT_URI, APP_CALLBACK
// KV binding: HANDOFF

export const VERSION = "0.3.0";
const AUTHORIZE_URL = "https://www.tiktok.com/v2/auth/authorize/";
const TOKEN_URL = "https://open.tiktokapis.com/v2/oauth/token/";
const REVOKE_URL = "https://open.tiktokapis.com/v2/oauth/revoke/";
const ALLOWED_SCOPES = ["user.info.basic", "user.info.profile", "user.info.stats", "video.list", "video.upload"];
const DEFAULT_SCOPES = ["user.info.basic", "user.info.profile", "user.info.stats", "video.list"];
const STATE_MAX_AGE_SECONDS = 600;
const HANDOFF_TTL_SECONDS = 120;
const MIN_SECRET_LENGTH = 32;
const encoder = new TextEncoder();

export default {
  async fetch(request, env) {
    try {
      return await route(request, env);
    } catch (error) {
      // Never echo internals or tokens.
      return json({ error: "internal_error", message: "Interner Fehler im Verbindungsdienst." }, 500);
    }
  },
};

async function route(request, env) {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, "") || "/";
  const method = request.method.toUpperCase();

  if (method === "GET" && path === "/health") return json({ ok: true, service: "boketta-connect" });
  if (method === "GET" && path === "/v1/share/tiktok/callback") return forwardToApp("creatorstudio://share/tiktok", url.searchParams);
  if (method === "GET" && path === "/v1/oauth/tiktok/callback") return callback(url, env);

  const authProblem = await authenticate(request, env);
  if (authProblem) return authProblem;

  if (method === "GET" && path === "/v1/health") {
    return json({
      ok: true, service: "boketta-connect", version: VERSION,
      tiktok_configured: tiktokConfigured(env), redirect_uri: env.TIKTOK_REDIRECT_URI || null,
    });
  }
  if (method === "POST" && path === "/v1/oauth/tiktok/start") return start(request, env);
  if (method === "POST" && path === "/v1/oauth/tiktok/handoff") return handoff(request, env);
  if (method === "POST" && path === "/v1/oauth/tiktok/refresh") return refresh(request, env);
  if (method === "POST" && path === "/v1/oauth/tiktok/revoke") return revoke(request, env);
  return json({ error: "not_found", message: "Unbekannter Pfad." }, 404);
}

// ---------------------------------------------------------------- auth

async function authenticate(request, env) {
  const expected = env.APP_TOKEN || "";
  if (expected.length < MIN_SECRET_LENGTH) {
    return json({ error: "not_configured", message: "APP_TOKEN fehlt oder ist kürzer als 32 Zeichen." }, 503);
  }
  const header = request.headers.get("Authorization") || "";
  const given = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!(await timingSafeEqual(given, expected))) return json({ error: "unauthorized", message: "Ungültiges App-Token." }, 401);
  return null;
}

async function timingSafeEqual(a, b) {
  // Compare HMAC digests so the comparison time does not depend on the token content.
  const key = await crypto.subtle.importKey("raw", crypto.getRandomValues(new Uint8Array(32)), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const [da, db] = await Promise.all([crypto.subtle.sign("HMAC", key, encoder.encode(a)), crypto.subtle.sign("HMAC", key, encoder.encode(b))]);
  const va = new Uint8Array(da), vb = new Uint8Array(db);
  let diff = 0;
  for (let i = 0; i < va.length; i++) diff |= va[i] ^ vb[i];
  return diff === 0 && a.length === b.length;
}

function tiktokConfigured(env) {
  return Boolean(env.TIKTOK_CLIENT_KEY && env.TIKTOK_CLIENT_SECRET && env.TIKTOK_REDIRECT_URI && env.HANDOFF &&
    (env.STATE_SECRET || "").length >= MIN_SECRET_LENGTH && String(env.TIKTOK_REDIRECT_URI).startsWith("https://"));
}

// ---------------------------------------------------------------- OAuth

async function start(request, env) {
  if (!tiktokConfigured(env)) {
    return json({ error: "not_configured", message: "TikTok-Zugangsdaten, Redirect-URI, STATE_SECRET oder KV fehlen." }, 404);
  }
  const body = await readJSON(request);
  const requested = String(body.scope || "").split(",").map((s) => s.trim()).filter(Boolean);
  const scopes = (requested.length ? requested : DEFAULT_SCOPES).filter((s) => ALLOWED_SCOPES.includes(s));
  if (!scopes.includes("user.info.basic")) scopes.unshift("user.info.basic");
  const state = await signState({ n: randomHex(16), t: nowSeconds(), s: scopes.join(",") }, env.STATE_SECRET);
  const params = new URLSearchParams({
    client_key: env.TIKTOK_CLIENT_KEY,
    response_type: "code",
    scope: scopes.join(","),
    redirect_uri: env.TIKTOK_REDIRECT_URI,
    state,
    // Always show TikTok's consent page so the user consciously picks the right account.
    disable_auto_auth: "1",
  });
  return json({ authorize_url: `${AUTHORIZE_URL}?${params.toString()}` });
}

async function callback(url, env) {
  const appCallback = env.APP_CALLBACK || "creatorstudio://oauth/tiktok";
  const fail = (code, description) => redirect(`${appCallback}?${new URLSearchParams({ error: code, error_description: description })}`);
  if (!tiktokConfigured(env)) return fail("not_configured", "Verbindungsdienst nicht vollständig eingerichtet.");
  const params = url.searchParams;
  if (params.get("error")) return fail(params.get("error"), params.get("error_description") || "Anmeldung abgelehnt.");
  const code = params.get("code");
  const state = await verifyState(params.get("state") || "", env.STATE_SECRET);
  if (!state) return fail("invalid_state", "Ungültige oder abgelaufene Anmeldung (älter als 10 Minuten).");
  if (!code) return fail("missing_code", "TikTok hat keinen Code geliefert.");

  const token = await tokenRequest(env, {
    grant_type: "authorization_code", code, redirect_uri: env.TIKTOK_REDIRECT_URI,
  });
  if (!token.ok) return fail(token.error, token.message);

  const id = randomHex(32);
  await env.HANDOFF.put(`handoff:${id}`, JSON.stringify({ ...token.tokens, issued_at: nowSeconds() }), { expirationTtl: HANDOFF_TTL_SECONDS });
  return redirect(`${appCallback}?${new URLSearchParams({ handoff: id })}`);
}

async function handoff(request, env) {
  if (!env.HANDOFF) return json({ error: "not_configured", message: "KV-Bindung HANDOFF fehlt." }, 404);
  const body = await readJSON(request);
  const id = String(body.handoff || "");
  if (!/^[0-9a-f]{64}$/.test(id)) return json({ error: "invalid_handoff", message: "Ungültiger Übergabecode." }, 400);
  const key = `handoff:${id}`;
  const stored = await env.HANDOFF.get(key);
  if (!stored) return json({ error: "handoff_expired", message: "Übergabe abgelaufen oder bereits verwendet." }, 410);
  await env.HANDOFF.delete(key); // one-time
  const tokens = JSON.parse(stored);
  if (nowSeconds() - (tokens.issued_at || 0) > HANDOFF_TTL_SECONDS) {
    return json({ error: "handoff_expired", message: "Übergabe abgelaufen." }, 410);
  }
  delete tokens.issued_at;
  return json(tokens);
}

async function refresh(request, env) {
  if (!tiktokConfigured(env)) return json({ error: "not_configured", message: "TikTok nicht eingerichtet." }, 404);
  const body = await readJSON(request);
  const refreshToken = String(body.refresh_token || "");
  if (!refreshToken) return json({ error: "invalid_request", message: "refresh_token fehlt." }, 400);
  const token = await tokenRequest(env, { grant_type: "refresh_token", refresh_token: refreshToken });
  if (!token.ok) return json({ error: token.error, message: token.message }, 400);
  return json(token.tokens);
}

async function revoke(request, env) {
  if (!tiktokConfigured(env)) return json({ error: "not_configured", message: "TikTok nicht eingerichtet." }, 404);
  const body = await readJSON(request);
  const token = String(body.token || "");
  if (!token) return json({ error: "invalid_request", message: "token fehlt." }, 400);
  const response = await fetch(REVOKE_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_key: env.TIKTOK_CLIENT_KEY, client_secret: env.TIKTOK_CLIENT_SECRET, token }),
  });
  return json({ ok: response.ok }, response.ok ? 200 : 502);
}

async function tokenRequest(env, fields) {
  const response = await fetch(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded", "Cache-Control": "no-cache" },
    body: new URLSearchParams({ client_key: env.TIKTOK_CLIENT_KEY, client_secret: env.TIKTOK_CLIENT_SECRET, ...fields }),
  });
  let payload = {};
  try { payload = await response.json(); } catch (_) { payload = {}; }
  if (!response.ok || payload.error || !payload.access_token) {
    return { ok: false, error: String(payload.error || `http_${response.status}`), message: String(payload.error_description || "Token-Austausch fehlgeschlagen.") };
  }
  const tokens = {};
  for (const key of ["access_token", "refresh_token", "expires_in", "refresh_expires_in", "scope", "open_id", "token_type"]) {
    if (payload[key] !== undefined) tokens[key] = payload[key];
  }
  return { ok: true, tokens };
}

// ---------------------------------------------------------------- helpers

async function signState(payload, secret) {
  const body = base64url(encoder.encode(JSON.stringify(payload)));
  const signature = await hmac(secret, body);
  return `${body}.${signature}`;
}

async function verifyState(state, secret) {
  const [body, signature] = state.split(".");
  if (!body || !signature) return null;
  const expected = await hmac(secret, body);
  if (!(await timingSafeEqual(signature, expected))) return null;
  try {
    const payload = JSON.parse(new TextDecoder().decode(fromBase64url(body)));
    if (typeof payload.t !== "number" || nowSeconds() - payload.t > STATE_MAX_AGE_SECONDS || payload.t > nowSeconds() + 60) return null;
    return payload;
  } catch (_) {
    return null;
  }
}

async function hmac(secret, data) {
  const key = await crypto.subtle.importKey("raw", encoder.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return base64url(new Uint8Array(await crypto.subtle.sign("HMAC", key, encoder.encode(data))));
}

function base64url(bytes) {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function fromBase64url(text) {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((text.length + 3) % 4);
  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
}

function randomHex(bytes) {
  return Array.from(crypto.getRandomValues(new Uint8Array(bytes)), (b) => b.toString(16).padStart(2, "0")).join("");
}

function nowSeconds() {
  return Math.floor(Date.now() / 1000);
}

async function readJSON(request) {
  try {
    const value = await request.json();
    return value && typeof value === "object" ? value : {};
  } catch (_) {
    return {};
  }
}

function json(value, status = 200) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
  });
}

function redirect(location) {
  return new Response(null, { status: 302, headers: { Location: location, "Cache-Control": "no-store" } });
}

function forwardToApp(base, params) {
  // Only forwards to the fixed app scheme – never to arbitrary URLs.
  const query = new URLSearchParams();
  for (const [key, value] of params) if (key.length < 64 && value.length < 512) query.append(key, value);
  const target = query.toString() ? `${base}?${query}` : base;
  const html = `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">` +
    `<title>Zurück zu Creator Studio</title><p style="font-family:-apple-system,sans-serif;padding:24px">` +
    `<a href="${target.replace(/&/g, "&amp;").replace(/"/g, "&quot;")}">Zurück zu Creator Studio</a></p>`;
  return new Response(html, { status: 302, headers: { Location: target, "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" } });
}
