const VALID_VERDICTS = new Set(["repeat", "want_to_try", "disliked", "liked"]);

async function hashVoter(voterToken, pepper) {
  const bytes = new TextEncoder().encode(`${voterToken}:${pepper || "paladares-default-pepper"}`);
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

      return Response.json({
        repeat: repeatRes.results || [],
        wantToTry: wantRes.results || [],
        disliked: dislikedRes.results || [],
        updatedAt: new Date().toISOString(),
      });
    }

    if (request.method === "POST" && url.pathname === "/vote") {
      let body;
      try {
        body = await request.json();
      } catch {
        return Response.json({ error: "invalid_json" }, { status: 400 });
      }

      const placeKey = cleanText(body?.placeKey, 80);
      const name = cleanText(body?.name, 120);
      const neighborhood = cleanText(body?.neighborhood, 100);
      const cuisine = cleanText(body?.cuisine, 60);
      const verdict = cleanText(body?.verdict, 20);
      const voterToken = cleanText(body?.voterToken, 128);
      const latitude = Number(body?.latitude);
      const longitude = Number(body?.longitude);

      if (
        !placeKey ||
        !name ||
        !VALID_VERDICTS.has(verdict) ||
        voterToken.length < 16 ||
        !Number.isFinite(latitude) ||
        !Number.isFinite(longitude) ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180
      ) {
        return Response.json({ error: "invalid_payload" }, { status: 400 });
      }

      const voterHash = await hashVoter(voterToken, env.VOTER_PEPPER);
      const now = new Date().toISOString();

      await env.DB.batch([
        env.DB.prepare(
          `INSERT INTO places (place_key, name, neighborhood, cuisine, latitude, longitude, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(place_key) DO UPDATE SET
             name = excluded.name,
             neighborhood = CASE WHEN excluded.neighborhood != '' THEN excluded.neighborhood ELSE places.neighborhood END,
             cuisine = CASE WHEN excluded.cuisine != '' THEN excluded.cuisine ELSE places.cuisine END,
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

      return Response.json({ ok: true });
    }

    if (request.method === "DELETE" && url.pathname === "/vote") {
      let body;
      try {
        body = await request.json();
      } catch {
        return Response.json({ error: "invalid_json" }, { status: 400 });
      }

      const placeKey = cleanText(body?.placeKey, 80);
      const voterToken = cleanText(body?.voterToken, 128);
      if (!placeKey || voterToken.length < 16) {
        return Response.json({ error: "invalid_payload" }, { status: 400 });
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

      return Response.json({ ok: true });
    }

    return new Response("Not Found", { status: 404 });
  },
};
