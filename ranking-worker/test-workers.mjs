import assert from "node:assert/strict";
import rankingWorker from "./src/index.js";
import oauthWorker from "../oauth-worker/src/index.js";

const PEPPER = "test-pepper-0123456789";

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

await test("ranking-worker POST /vote with (0, 0) coordinates returns 400", async () => {
  const res = await rankingWorker.fetch(
    postJson("https://ranking.example/vote", {
      placeKey: "place-123",
      name: "Casa Brava",
      verdict: "repeat",
      voterToken: "voter-token-0123456789",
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
      voterToken: "voter-token-0123456789",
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

if (process.exitCode) {
  console.error(`FAILED (${passed} passed before failure)`);
} else {
  console.log(`All ${passed} tests passed`);
}
