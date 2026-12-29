import { performance } from "node:perf_hooks";
import ranking from "./src/index.js";

const mode = process.argv.includes("--staging") ? "staging" : "smoke";
const targetURL = process.env.TARGET_URL || "";
const concurrency = Number(process.env.CONCURRENCY || (mode === "staging" ? 200 : 10));
const totalRequests = Number(process.env.TOTAL_REQUESTS || (mode === "staging" ? 5000 : 100));

const mockDB = {
  prepare: () => ({ bind: () => ({}) }),
  batch: async () => [
    { results: [{ id: "demo_1", name: "Demo", neighborhood: "Centro", cuisine: "Tapas", latitude: 40.4, longitude: -3.7, count: 12 }] },
    { results: [] },
    { results: [] },
  ],
};

async function hitOnce() {
  const start = performance.now();
  let status = 500;
  try {
    if (targetURL) {
      const res = await fetch(`${targetURL.replace(/\/$/, "")}/rankings`);
      status = res.status;
    } else {
      const res = await ranking.fetch(new Request("https://local.smoke/rankings"), { DB: mockDB });
      status = res.status;
    }
  } catch {
    status = 0;
  }
  return { ms: performance.now() - start, ok: status >= 200 && status < 300 };
}

async function run() {
  const latencies = [];
  let errors = 0;
  let next = 0;

  const workers = Array.from({ length: Math.min(concurrency, totalRequests) }, async () => {
    while (true) {
      const idx = next++;
      if (idx >= totalRequests) break;
      const result = await hitOnce();
      latencies.push(result.ms);
      if (!result.ok) errors += 1;
    }
  });

  const wallStart = performance.now();
  await Promise.all(workers);
  const wallSec = (performance.now() - wallStart) / 1000;

  latencies.sort((a, b) => a - b);
  const pct = (p) => latencies[Math.min(latencies.length - 1, Math.floor((p / 100) * latencies.length))] || 0;

  console.log(JSON.stringify({
    mode,
    target: targetURL || "local-in-process-smoke",
    totalRequests,
    concurrency,
    errors,
    errorRate: `${((errors / totalRequests) * 100).toFixed(2)}%`,
    rps: Number((totalRequests / wallSec).toFixed(1)),
    p50_ms: Number(pct(50).toFixed(2)),
    p95_ms: Number(pct(95).toFixed(2)),
    p99_ms: Number(pct(99).toFixed(2)),
  }, null, 2));

  if (errors > 0) process.exit(1);
}

run();
