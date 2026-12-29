const MAX_BODY_BYTES = 2048;
const RATE_WINDOW_MS = 60_000;
const RATE_MAX_REQ = 15;
const ipHits = new Map();

function securityHeaders() {
  return {
    "Content-Type": "application/json; charset=utf-8",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Cache-Control": "no-store",
    "Pragma": "no-cache",
    "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
  };
}

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: securityHeaders(),
  });
}

function checkIsolateRateLimit(ip) {
  const now = Date.now();
  const entry = ipHits.get(ip);
  if (!entry || now - entry.windowStart > RATE_WINDOW_MS) {
    if (ipHits.size > 1000) ipHits.clear();
    ipHits.set(ip, { windowStart: now, count: 1 });
    return true;
  }
  if (entry.count >= RATE_MAX_REQ) return false;
  entry.count += 1;
  return true;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return jsonResponse({ ok: true, service: "paladares-github-oauth" });
    }

    if (request.method !== "POST") {
      return jsonResponse({ error: "method_not_allowed" }, 405);
    }

    const clientIP = request.headers.get("CF-Connecting-IP") || "unknown";
    if (env.RATE_LIMITER) {
      const { success } = await env.RATE_LIMITER.limit({ key: clientIP });
      if (!success) {
        console.warn(JSON.stringify({
          event: "rate_limited",
          service: "paladares-github-oauth",
          method: request.method,
          path: url.pathname,
        }));
        return jsonResponse({ error: "rate_limited" }, 429);
      }
    } else if (!checkIsolateRateLimit(clientIP)) {
      console.warn(JSON.stringify({
        event: "rate_limited",
        service: "paladares-github-oauth",
        method: request.method,
        path: url.pathname,
      }));
      return jsonResponse({ error: "rate_limited" }, 429);
    }

    const contentLength = Number(request.headers.get("content-length") || "0");
    if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
      return jsonResponse({ error: "payload_too_large" }, 413);
    }

    const rawText = await request.text();
    if (rawText.length > MAX_BODY_BYTES) {
      return jsonResponse({ error: "payload_too_large" }, 413);
    }

    let body;
    try {
      body = JSON.parse(rawText);
    } catch {
      return jsonResponse({ error: "invalid_json" }, 400);
    }

    const { code, code_verifier, redirect_uri } = body ?? {};
    if (
      typeof code !== "string" ||
      code.length < 8 ||
      code.length > 256 ||
      typeof code_verifier !== "string" ||
      code_verifier.length < 43 ||
      code_verifier.length > 128 ||
      redirect_uri !== "paladares://oauth/github"
    ) {
      return jsonResponse({ error: "invalid_request" }, 400);
    }

    const ghResponse = await fetch("https://github.com/login/oauth/access_token", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify({
        client_id: env.GITHUB_CLIENT_ID,
        client_secret: env.GITHUB_CLIENT_SECRET,
        code,
        code_verifier,
        redirect_uri,
      }),
    });

    const data = await ghResponse.json();
    if (!ghResponse.ok || !data.access_token) {
      console.error(JSON.stringify({
        event: "token_exchange_failed",
        service: "paladares-github-oauth",
        status: ghResponse.status,
      }));
      return jsonResponse({ error: "token_exchange_failed" }, 502);
    }

    return jsonResponse({
      access_token: data.access_token,
      token_type: data.token_type ?? "bearer",
      scope: data.scope ?? "",
    });
  },
};
