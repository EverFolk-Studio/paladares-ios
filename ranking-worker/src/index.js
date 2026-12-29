const VALID_VERDICTS = new Set(["repeat", "want_to_try", "disliked", "liked"]);
const PLACE_KEY_REGEX = /^[a-zA-Z0-9._:-]{4,80}$/;
const VOTER_TOKEN_REGEX = /^[A-Za-z0-9_-]{32,128}$/;
const MAX_BODY_BYTES = 4096;
const RATE_WINDOW_MS = 60_000;
const RATE_MAX_WRITE_REQ = 30;
const ipWriteHits = new Map();

function securityHeaders(extra = {}) {
  return {
    "Content-Type": "application/json; charset=utf-8",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Cache-Control": "no-store",
    "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
    ...extra,
  };
}

function jsonResponse(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: securityHeaders(extraHeaders),
  });
}

function checkIsolateRateLimit(ip) {
  const now = Date.now();
  const entry = ipWriteHits.get(ip);
  if (!entry || now - entry.windowStart > RATE_WINDOW_MS) {
    if (ipWriteHits.size > 1000) ipWriteHits.clear();
    ipWriteHits.set(ip, { windowStart: now, count: 1 });
    return true;
  }
  if (entry.count >= RATE_MAX_WRITE_REQ) {
    return false;
  }
  entry.count += 1;
  return true;
}

async function readBoundedJson(request) {
  const contentLength = Number(request.headers.get("content-length") || "0");
  if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
    return { error: "payload_too_large", status: 413 };
  }
  const text = await request.text();
  if (text.length > MAX_BODY_BYTES) {
    return { error: "payload_too_large", status: 413 };
  }
  try {
    return { data: JSON.parse(text) };
  } catch {
    return { error: "invalid_json", status: 400 };
  }
}

async function hashVoter(voterToken, pepper) {
  const bytes = new TextEncoder().encode(`${voterToken}:${pepper}`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function cleanText(value, maxLen) {
  if (typeof value !== "string") return "";
  return value.trim().slice(0, maxLen);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const clientIP = request.headers.get("CF-Connecting-IP") || "unknown";

    if (request.method === "GET" && url.pathname === "/health") {
      return jsonResponse({ ok: true, service: "paladares-ranking" });
    }

    if (request.method === "GET" && url.pathname === "/rankings") {
      const limitParam = Number.parseInt(url.searchParams.get("limit") || "25", 10);
      const limit = Number.isFinite(limitParam) ? Math.min(Math.max(limitParam, 1), 50) : 25;

      const [repeatRes, wantRes, dislikedRes] = await env.DB.batch([
        env.DB.prepare(
          `SELECT place_key AS id, name, neighborhood, cuisine, latitude, longitude, repeat_count AS count
           FROM places WHERE repeat_count > 0
           ORDER BY repeat_count DESC, updated_at DESC LIMIT ?`
        ).bind(limit),
        env.DB.prepare(
          `SELECT place_key AS id, name, neighborhood, cuisine, latitude, longitude, want_to_try_count AS count
           FROM places WHERE want_to_try_count > 0
           ORDER BY want_to_try_count DESC, updated_at DESC LIMIT ?`
        ).bind(limit),
        env.DB.prepare(
          `SELECT place_key AS id, name, neighborhood, cuisine, latitude, longitude, disliked_count AS count
           FROM places WHERE disliked_count > 0
           ORDER BY disliked_count DESC, updated_at DESC LIMIT ?`
        ).bind(limit),
      ]);

      return jsonResponse(
        {
          repeat: repeatRes.results || [],
          wantToTry: wantRes.results || [],
          disliked: dislikedRes.results || [],
          updatedAt: new Date().toISOString(),
        },
        200,
        { "Cache-Control": "public, max-age=30, s-maxage=60" }
      );
    }

    if (url.pathname === "/vote" && (request.method === "POST" || request.method === "DELETE")) {
      if (typeof env.VOTER_PEPPER !== "string" || env.VOTER_PEPPER.length < 16) {
        console.error(JSON.stringify({
          event: "server_misconfigured",
          service: "paladares-ranking",
          method: request.method,
          path: url.pathname,
        }));
        return jsonResponse({ error: "server_misconfigured" }, 500);
      }

      if (env.RATE_LIMITER) {
        const { success } = await env.RATE_LIMITER.limit({ key: clientIP });
        if (!success) {
          console.warn(JSON.stringify({
            event: "rate_limited",
            service: "paladares-ranking",
            method: request.method,
            path: url.pathname,
          }));
          return jsonResponse({ error: "rate_limited" }, 429);
        }
      } else if (!checkIsolateRateLimit(clientIP)) {
        console.warn(JSON.stringify({
          event: "rate_limited",
          service: "paladares-ranking",
          method: request.method,
          path: url.pathname,
        }));
        return jsonResponse({ error: "rate_limited" }, 429);
      }

      const parsed = await readBoundedJson(request);
      if (parsed.error) return jsonResponse({ error: parsed.error }, parsed.status);
      const body = parsed.data;

      if (request.method === "POST") {
        const placeKey = cleanText(body?.placeKey, 80);
        const name = cleanText(body?.name, 120);
        const neighborhood = cleanText(body?.neighborhood, 100);
        const cuisine = cleanText(body?.cuisine, 60);
        const verdict = cleanText(body?.verdict, 20);
        const voterToken = cleanText(body?.voterToken, 128);
        const latitude = Number(body?.latitude);
        const longitude = Number(body?.longitude);

        const validCoordinates =
          Number.isFinite(latitude) &&
          Number.isFinite(longitude) &&
          latitude >= -90 &&
          latitude <= 90 &&
          longitude >= -180 &&
          longitude <= 180 &&
          !(latitude === 0 && longitude === 0);

        if (
          !PLACE_KEY_REGEX.test(placeKey) ||
          !name ||
          !VALID_VERDICTS.has(verdict) ||
          !VOTER_TOKEN_REGEX.test(voterToken) ||
          !validCoordinates
        ) {
          return jsonResponse({ error: "invalid_payload" }, 400);
        }

        const voterHash = await hashVoter(voterToken, env.VOTER_PEPPER);
        const now = new Date().toISOString();

        await env.DB.batch([
          env.DB.prepare(
            `INSERT INTO places (place_key, name, neighborhood, cuisine, latitude, longitude, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?)
             ON CONFLICT(place_key) DO UPDATE SET
               neighborhood = CASE WHEN places.neighborhood = '' THEN excluded.neighborhood ELSE places.neighborhood END,
               cuisine = CASE WHEN places.cuisine = '' THEN excluded.cuisine ELSE places.cuisine END,
               updated_at = excluded.updated_at`
          ).bind(placeKey, name, neighborhood, cuisine, latitude, longitude, now),

          env.DB.prepare(
            `INSERT INTO votes (place_key, voter_hash, verdict, updated_at)
             VALUES (?, ?, ?, ?)
             ON CONFLICT(place_key, voter_hash) DO UPDATE SET
               verdict = excluded.verdict,
               updated_at = excluded.updated_at`
          ).bind(placeKey, voterHash, verdict, now),

          env.DB.prepare(
            `UPDATE places SET
               repeat_count = (SELECT COUNT(*) FROM votes WHERE place_key = ? AND verdict = 'repeat'),
               want_to_try_count = (SELECT COUNT(*) FROM votes WHERE place_key = ? AND verdict = 'want_to_try'),
               disliked_count = (SELECT COUNT(*) FROM votes WHERE place_key = ? AND verdict = 'disliked'),
               updated_at = ?
             WHERE place_key = ?`
          ).bind(placeKey, placeKey, placeKey, now, placeKey),
        ]);

        return jsonResponse({ ok: true });
      }

      // DELETE /vote
      const placeKey = cleanText(body?.placeKey, 80);
      const voterToken = cleanText(body?.voterToken, 128);
      if (!PLACE_KEY_REGEX.test(placeKey) || !VOTER_TOKEN_REGEX.test(voterToken)) {
        return jsonResponse({ error: "invalid_payload" }, 400);
      }

      const voterHash = await hashVoter(voterToken, env.VOTER_PEPPER);
      const now = new Date().toISOString();

      await env.DB.batch([
        env.DB.prepare(`DELETE FROM votes WHERE place_key = ? AND voter_hash = ?`).bind(placeKey, voterHash),
        env.DB.prepare(
          `UPDATE places SET
             repeat_count = (SELECT COUNT(*) FROM votes WHERE place_key = ? AND verdict = 'repeat'),
             want_to_try_count = (SELECT COUNT(*) FROM votes WHERE place_key = ? AND verdict = 'want_to_try'),
             disliked_count = (SELECT COUNT(*) FROM votes WHERE place_key = ? AND verdict = 'disliked'),
             updated_at = ?
           WHERE place_key = ?`
        ).bind(placeKey, placeKey, placeKey, now, placeKey),
      ]);

      return jsonResponse({ ok: true });
    }

    return new Response("Not Found", { status: 404, headers: securityHeaders({ "Content-Type": "text/plain; charset=utf-8" }) });
  },
};
