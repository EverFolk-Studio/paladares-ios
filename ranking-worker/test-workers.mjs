import assert from "node:assert/strict";
import rankingWorker from "./src/index.js";
import oauthWorker from "../oauth-worker/src/index.js";

const PEPPER = "test-pepper-0123456789";
const VALID_TOKEN = "A".repeat(43);

let passed = 0;
async function test(name, fn) {
  try {
    await fn();
    passed += 1;
    console.log(`ok - ${name}`);
  } catch (error) {
    console.error(`not ok - ${name}`);
    console.error(error);
    process.exitCode = 1;
  }
}

function postJson(url, body, headers = {}) {
  return new Request(url, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

function deleteJson(url, body, headers = {}) {
  return new Request(url, {
    method: "DELETE",
    headers: { "Content-Type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

function makeMockDB() {
  const statements = [];
  return {
    statements,
    prepare(sql) {
      return {
        sql,
        args: [],
        bind(...args) {
          this.args = args;
          return this;
        },
      };
    },
    async batch(stmts) {
      statements.push(...stmts);
      return stmts.map(() => ({ results: [] }));
    },
  };
}

await test("ranking-worker GET /health returns 200 ok with security headers", async () => {
  const res = await rankingWorker.fetch(new Request("https://ranking.example/health"), {});
  assert.equal(res.status, 200);
  const data = await res.json();
  assert.equal(data.ok, true);
  assert.equal(res.headers.get("Strict-Transport-Security"), "max-age=31536000; includeSubDomains");
  assert.equal(res.headers.get("X-Frame-Options"), "DENY");
  assert.equal(res.headers.get("Cache-Control"), "no-store");
});

await test("ranking-worker POST /vote without VOTER_PEPPER returns 500", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: "voter-token-0123456789",
      latitude: 40.4,
      longitude: -3.7,
    }),
    {}
  );
  assert.equal(res.status, 500);
  const data = await res.json();
  assert.equal(data.error, "server_misconfigured");
});

await test("ranking-worker POST /vote with invalid placeKey returns 400", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "x",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: VALID_TOKEN,
      latitude: 40.4,
      longitude: -3.7,
    }),
    { VOTER_PEPPER: PEPPER }
  );
  assert.equal(res.status, 400);
  const data = await res.json();
  assert.equal(data.error, "invalid_payload");
});

await test("ranking-worker POST /vote with (0, 0) coordinates returns 400", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: VALID_TOKEN,
      latitude: 0,
      longitude: 0,
    }),
    { VOTER_PEPPER: PEPPER }
  );
  assert.equal(res.status, 400);
  const data = await res.json();
  assert.equal(data.error, "invalid_payload");
});

await test("ranking-worker POST /vote with body > 4096 bytes returns 413", async () => {
  const hugeNotes = "a".repeat(5000);
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: VALID_TOKEN,
      latitude: 40.4,
      longitude: -3.7,
      notes: hugeNotes,
    }),
    { VOTER_PEPPER: PEPPER }
  );
  assert.equal(res.status, 413);
  const data = await res.json();
  assert.equal(data.error, "payload_too_large");
});

await test("ranking-worker POST /vote with short voterToken returns 400", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: "voter-token-0123456789",
      latitude: 40.4,
      longitude: -3.7,
    }),
    { VOTER_PEPPER: PEPPER }
  );
  assert.equal(res.status, 400);
  const data = await res.json();
  assert.equal(data.error, "invalid_payload");
});

await test("ranking-worker POST /vote with non URL-safe voterToken returns 400", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: `${"a".repeat(40)}$!@#`,
      latitude: 40.4,
      longitude: -3.7,
    }),
    { VOTER_PEPPER: PEPPER }
  );
  assert.equal(res.status, 400);
  const data = await res.json();
  assert.equal(data.error, "invalid_payload");
});

await test("ranking-worker DELETE /vote with weak or invalid voterToken returns 400", async () => {
  for (const voterToken of ["short-token", `${"a".repeat(40)}abc def`, "a".repeat(40) + "/"]) {
    const res = await rankingWorker.fetch(
      deleteJson("https://ranking.example/vote", { placeKey: "place-123", voterToken }),
      { VOTER_PEPPER: PEPPER, DB: makeMockDB() }
    );
    assert.equal(res.status, 400);
    const data = await res.json();
    assert.equal(data.error, "invalid_payload");
  }
});

await test("ranking-worker POST /vote with valid URL-safe 43-char token returns 200 and preserves places.name on conflict", async () => {
  const db = makeMockDB();
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      neighborhood: "Malasaña",
      cuisine: "Tapas",
      verdict: "repeat",
      voterToken: VALID_TOKEN,
      latitude: 40.4,
      longitude: -3.7,
    }),
    { VOTER_PEPPER: PEPPER, DB: db }
  );
  assert.equal(res.status, 200);
  const data = await res.json();
  assert.equal(data.ok, true);
  assert.equal(db.statements.length, 3);
  const placeUpsert = db.statements[0].sql;
  assert.ok(!placeUpsert.includes("name = excluded.name"));
  assert.ok(!placeUpsert.includes("name=excluded.name"));
  assert.ok(placeUpsert.includes("places.neighborhood = ''"));
  assert.ok(placeUpsert.includes("places.cuisine = ''"));
});

await test("ranking-worker mock RATE_LIMITER denying request returns 429", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: VALID_TOKEN,
      latitude: 40.4,
      longitude: -3.7,
    }),
    {
      VOTER_PEPPER: PEPPER,
      DB: makeMockDB(),
      RATE_LIMITER: { limit: async () => ({ success: false }) },
    }
  );
  assert.equal(res.status, 429);
  const data = await res.json();
  assert.equal(data.error, "rate_limited");
});

await test("ranking-worker GET /unknown returns 404 with X-Frame-Options DENY", async () => {
  const res = await rankingWorker.fetch(new Request("https://ranking.example/unknown"), {});
  assert.equal(res.status, 404);
  assert.equal(res.headers.get("X-Frame-Options"), "DENY");
});

await test("oauth-worker GET / returns 405 with Cache-Control no-store", async () => {
  const res = await oauthWorker.fetch(new Request("https://oauth.example/"), {});
  assert.equal(res.status, 405);
  assert.equal(res.headers.get("Cache-Control"), "no-store");
  const data = await res.json();
  assert.equal(data.error, "method_not_allowed");
});

await test("oauth-worker POST with short code_verifier returns 400", async () => {
  const res = await oauthWorker.fetch(
    postJson("https://oauth.example/", {
      code: "abcdefgh",
      code_verifier: "too-short",
      redirect_uri: "paladares://oauth/github",
    }),
    {}
  );
  assert.equal(res.status, 400);
  const data = await res.json();
  assert.equal(data.error, "invalid_request");
});

await test("oauth-worker mock RATE_LIMITER denying request returns 429", async () => {
  const res = await oauthWorker.fetch(
    postJson("https://oauth.example/", {
      code: "abcdefgh",
      code_verifier: "a".repeat(43),
      redirect_uri: "paladares://oauth/github",
    }),
    { RATE_LIMITER: { limit: async () => ({ success: false }) } }
  );
  assert.equal(res.status, 429);
  const data = await res.json();
  assert.equal(data.error, "rate_limited");
});

await test("ranking-worker GET /rankings sets short public edge Cache-Control", async () => {
  const db = {
    prepare: () => ({ bind: () => ({}) }),
    batch: async () => [{ results: [] }, { results: [] }, { results: [] }],
  };
  const res = await rankingWorker.fetch(new Request("https://ranking.example/rankings"), { DB: db });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("Cache-Control"), "public, max-age=30, s-maxage=60");
});

if (process.exitCode) {
  console.error(`FAILED (${passed} passed before failure)`);
} else {
  console.log(`All ${passed} tests passed`);
}
