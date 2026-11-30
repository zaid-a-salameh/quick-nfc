/**
 * Quick NFC - Google Places Autocomplete Proxy Worker
 *
 * Keeps GOOGLE_MAPS_API_KEY encrypted in Cloudflare Secrets, validates inputs,
 * enforces CORS allowlist & per-IP rate limiting, enforces a hard monthly free-tier
 * cap in D1 (without any daily limit), and caches hot queries at the edge.
 */

const GOOGLE_AUTOCOMPLETE_URL =
  "https://places.googleapis.com/v1/places:autocomplete";

const GOOGLE_FIELD_MASK = [
  "suggestions.placePrediction.placeId",
  "suggestions.placePrediction.structuredFormat.mainText.text",
  "suggestions.placePrediction.structuredFormat.secondaryText.text",
  "suggestions.placePrediction.text.text",
].join(",");

const ALLOWED_EXACT_ORIGINS = new Set([
  "https://quicknfc.link",
  "https://www.quicknfc.link",
  "https://zaid-a-salameh.github.io",
]);

const LOCALHOST_ORIGIN_REGEX = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i;
const SESSION_TOKEN_REGEX = /^[A-Za-z0-9_-]{8,64}$/;
const ALLOWED_LANGUAGES = new Set([
  "en",
  "ar",
  "de",
  "es",
  "fr",
  "hi",
  "ja",
  "pt",
  "ru",
  "zh",
]);

const MONTHLY_GOOGLE_LIMIT = 9500;
const CACHE_TTL_SECONDS = 21600; // 6 hours
const MAX_BODY_BYTES = 2048;

function currentUtcMonth() {
  return new Date().toISOString().slice(0, 7);
}

function isAllowedOrigin(origin) {
  if (!origin) return false;
  return (
    ALLOWED_EXACT_ORIGINS.has(origin) || LOCALHOST_ORIGIN_REGEX.test(origin)
  );
}

function buildCorsHeaders(origin) {
  const headers = new Headers();
  if (origin && isAllowedOrigin(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Vary", "Origin");
    headers.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
    headers.set(
      "Access-Control-Allow-Headers",
      "Content-Type, X-QuickNFC-Client",
    );
    headers.set("Access-Control-Max-Age", "86400");
  }
  return headers;
}

function jsonResponse(body, status, origin, extraHeaders = {}) {
  const headers = buildCorsHeaders(origin);
  headers.set("Content-Type", "application/json; charset=utf-8");
  for (const [k, v] of Object.entries(extraHeaders)) {
    headers.set(k, v);
  }
  return new Response(JSON.stringify(body), { status, headers });
}

async function getMonthlyUsed(env, month) {
  if (!env.QUOTA_DB) return 0;
  const row = await env.QUOTA_DB.prepare(
    "SELECT used FROM monthly_quota WHERE month = ?",
  )
    .bind(month)
    .first();
  return Number(row?.used ?? 0);
}

async function reserveMonthlyUnit(env, month) {
  if (!env.QUOTA_DB) return true;
  await env.QUOTA_DB.prepare(
    "INSERT OR IGNORE INTO monthly_quota (month, used) VALUES (?, 0)",
  )
    .bind(month)
    .run();
  const upd = await env.QUOTA_DB.prepare(
    "UPDATE monthly_quota SET used = used + 1 WHERE month = ? AND used < ?",
  )
    .bind(month, MONTHLY_GOOGLE_LIMIT)
    .run();
  return Number(upd?.meta?.changes ?? 0) > 0;
}

async function markMonthExhausted(env, month) {
  if (!env.QUOTA_DB) return;
  await env.QUOTA_DB.prepare(
    "INSERT INTO monthly_quota (month, used) VALUES (?, ?) ON CONFLICT(month) DO UPDATE SET used = MAX(used, excluded.used)",
  )
    .bind(month, MONTHLY_GOOGLE_LIMIT)
    .run();
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const origin = request.headers.get("Origin");

    if (origin && !isAllowedOrigin(origin)) {
      return jsonResponse({ error: "origin_not_allowed" }, 403, null);
    }

    if (
      request.method === "OPTIONS" &&
      (url.pathname === "/v1/places/autocomplete" ||
        url.pathname === "/v1/places/status")
    ) {
      return new Response(null, {
        status: 204,
        headers: buildCorsHeaders(origin),
      });
    }

    if (request.method === "GET" && url.pathname === "/health") {
      return jsonResponse({ ok: true, service: "quick-nfc" }, 200, origin);
    }

    if (request.method === "GET" && url.pathname === "/v1/places/status") {
      try {
        const month = currentUtcMonth();
        const used = await getMonthlyUsed(env, month);
        const exhausted = used >= MONTHLY_GOOGLE_LIMIT;
        return jsonResponse(
          { available: !exhausted, quotaExhausted: exhausted },
          200,
          origin,
          { "Cache-Control": "public, max-age=60" },
        );
      } catch (error) {
        const msg = error instanceof Error ? error.message : String(error);
        console.error(
          JSON.stringify({
            message: "status lookup error",
            error: msg,
            path: url.pathname,
          }),
        );
        return jsonResponse(
          { available: true, quotaExhausted: false },
          200,
          origin,
        );
      }
    }

    if (
      request.method !== "POST" ||
      url.pathname !== "/v1/places/autocomplete"
    ) {
      return jsonResponse({ error: "not_found" }, 404, origin);
    }

    const clientIp = request.headers.get("CF-Connecting-IP") || "unknown";

    try {
      if (env.PLACES_RATE_LIMITER) {
        const { success } = await env.PLACES_RATE_LIMITER.limit({
          key: clientIp,
        });
        if (!success) {
          return jsonResponse({ error: "rate_limited" }, 429, origin, {
            "Retry-After": "60",
          });
        }
      }

      const contentLength = Number(request.headers.get("Content-Length") || 0);
      if (contentLength > MAX_BODY_BYTES) {
        return jsonResponse({ error: "payload_too_large" }, 413, origin);
      }

      const rawBody = await request.text();
      if (rawBody.length > MAX_BODY_BYTES) {
        return jsonResponse({ error: "payload_too_large" }, 413, origin);
      }

      let payload;
      try {
        payload = JSON.parse(rawBody);
      } catch {
        return jsonResponse({ error: "invalid_json" }, 400, origin);
      }

      const rawInput = typeof payload?.input === "string" ? payload.input : "";
      const trimmedInput = rawInput.trim();
      if (trimmedInput.length < 2 || trimmedInput.length > 120) {
        return jsonResponse({ error: "invalid_input" }, 400, origin);
      }

      const requestedLang =
        typeof payload?.languageCode === "string"
          ? payload.languageCode.trim().toLowerCase()
          : "en";
      const languageCode = ALLOWED_LANGUAGES.has(requestedLang)
        ? requestedLang
        : "en";

      const rawToken =
        typeof payload?.sessionToken === "string"
          ? payload.sessionToken.trim()
          : "";
      const sessionToken = SESSION_TOKEN_REGEX.test(rawToken) ? rawToken : "";

      const cacheUrl = `https://cache.quick-nfc.internal/v1/places/autocomplete?lang=${encodeURIComponent(
        languageCode,
      )}&q=${encodeURIComponent(trimmedInput.toLowerCase())}`;
      const cacheKey = new Request(cacheUrl, { method: "GET" });
      const edgeCache = caches.default;

      const cached = await edgeCache.match(cacheKey);
      if (cached) {
        const headers = buildCorsHeaders(origin);
        headers.set("Content-Type", "application/json; charset=utf-8");
        headers.set("X-Cache", "HIT");
        return new Response(cached.body, { status: 200, headers });
      }

      const month = currentUtcMonth();
      const reserved = await reserveMonthlyUnit(env, month);
      if (!reserved) {
        return jsonResponse(
          {
            error: "monthly_quota_exceeded",
            quotaExhausted: true,
            suggestions: [],
          },
          503,
          origin,
          { "Cache-Control": "no-store" },
        );
      }

      if (!env.GOOGLE_MAPS_API_KEY) {
        console.error(
          JSON.stringify({
            message: "missing api key secret",
            path: url.pathname,
          }),
        );
        return jsonResponse({ error: "server_misconfigured" }, 500, origin);
      }

      const googleBody = {
        input: trimmedInput,
        languageCode,
        ...(sessionToken ? { sessionToken } : {}),
      };

      const upstream = await fetch(GOOGLE_AUTOCOMPLETE_URL, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Goog-Api-Key": env.GOOGLE_MAPS_API_KEY,
          "X-Goog-FieldMask": GOOGLE_FIELD_MASK,
        },
        body: JSON.stringify(googleBody),
      });

      if (upstream.status === 429) {
        await markMonthExhausted(env, month);
        return jsonResponse(
          {
            error: "monthly_quota_exceeded",
            quotaExhausted: true,
            suggestions: [],
          },
          503,
          origin,
          { "Cache-Control": "no-store" },
        );
      }

      if (!upstream.ok) {
        console.error(
          JSON.stringify({
            message: "google places upstream error",
            status: upstream.status,
            path: url.pathname,
          }),
        );
        return jsonResponse(
          { error: "upstream_error", suggestions: [] },
          502,
          origin,
        );
      }

      const data = await upstream.json();
      const responsePayload = {
        suggestions: Array.isArray(data?.suggestions) ? data.suggestions : [],
      };
      const serialized = JSON.stringify(responsePayload);

      const toCache = new Response(serialized, {
        status: 200,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": `public, max-age=${CACHE_TTL_SECONDS}`,
        },
      });
      ctx.waitUntil(edgeCache.put(cacheKey, toCache));

      const responseHeaders = buildCorsHeaders(origin);
      responseHeaders.set("Content-Type", "application/json; charset=utf-8");
      responseHeaders.set("X-Cache", "MISS");
      return new Response(serialized, {
        status: 200,
        headers: responseHeaders,
      });
    } catch (error) {
      const msg = error instanceof Error ? error.message : String(error);
      console.error(
        JSON.stringify({
          message: "unhandled worker error",
          error: msg,
          path: url.pathname,
        }),
      );
      return jsonResponse({ error: "internal_error" }, 500, origin);
    }
  },
};
