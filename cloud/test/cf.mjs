// A stand-in for the parts of Cloudflare's API the app uses, for tests on this PC. What the app uploads is checked like the real service
// checks it and then really runs in Cloudflare's own local runtime. GitHub's stand-in and scripted AI answers are on the same port.
// node test/cf.mjs <port>    port = the APIs, port + 1 = the deployed engine. It ends by itself after five minutes, or with GET /_end.
import { Miniflare, convertV4MiniflareOptions } from "miniflare"; import http from "node:http"; import { GitHub, fresh } from "./github.mjs"; import * as C from "./chrome.mjs";
const P = Number(process.argv[2] || 18990), slow = Number(process.argv[3] || 400), work = fresh("app" + P);
const g = new GitHub({ work, token: "gh-good", base: `http://127.0.0.1:${P}` }).repo("me/akatsuki-cloud"); const A = "acc1"; const cf = { db: null, script: null, flow: null, cron: null, sub: "", open: false, log: [], deploys: 0 }; const CP = P + 7; const chrome = C.has ? await C.chrome(CP) : null; let mf = null, asked = 0, talk = [];
const PLAN = '{"tasks":[{"agent":"engineering","name":"Build the page","brief":"Write index.html, sum.js and sum.test.js","needs":[]}]}';
const files = (op) => `Ready.\n===FILE: index.html===\n<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Sum</title><meta name="viewport" content="width=device-width"></head><body><h1 id="r"></h1><script type="module">import { sum } from "./sum.js"; document.getElementById("r").textContent = "2 + 3 = " + sum(2, 3);</script></body></html>\n===END===\n===FILE: sum.js===\nexport const sum = (a, b) => a ${op} b;\n===END===\n===FILE: package.json===\n{"type":"module","scripts":{"test":"node --test"}}\n===END===\n===FILE: sum.test.js===\nimport test from "node:test"; import assert from "node:assert"; import { sum } from "./sum.js"; test("adds", () => assert.equal(sum(2, 3), 5));\n===END===`;
const LOOKS = [{ action: "open", url: "https://www.iana.org/help/example-domains" }, { action: "scroll", to: "down" }, { action: "follow", text: "root zone" }];
const say = (x, all) => (all.some((m) => m.content.includes("Look at https://")) && !x.includes("Write the review") ? (x.includes("Plan the smallest") ? '{"tasks":[{"agent":"research","name":"Look at the page","brief":"Use the browser","needs":[]}]}' : ((n) => (LOOKS[n] ? JSON.stringify({ tool: "browser", args: LOOKS[n] }) : "The page explains which domains are kept for examples."))(all.filter((m) => m.content.startsWith("Result of browser")).length)) : x.includes("Plan the smallest") ? PLAN : x.includes("Write the review") ? "Ready. The tests passed." : x.includes("Repair round") ? files("+") : x.includes("single word: ready") ? "ready" : files("-"));
const J = (s, code, o) => { s.writeHead(code, { "content-type": "application/json" }); s.end(JSON.stringify(o)); }; const good = (s, result) => J(s, 200, { success: true, errors: [], result }); const no = (s, code, n, message) => J(s, code, { success: false, errors: [{ code: n, message }], result: null });
async function deploy() {
  // Everything has to be there, exactly as at the real service: the program, its database and its workflow.
  if (!cf.script || !cf.db || !cf.flow) return; if (mf) await mf.dispose(); const bind = cf.script.meta.bindings; const plain = Object.fromEntries(bind.filter((b) => ["plain_text", "secret_text"].includes(b.type)).map((b) => [b.name, b.text]));
  mf = new Miniflare(convertV4MiniflareOptions({ port: P + 1, host: "127.0.0.1", resourcePersistencePath: work + "/state", workers: [{ name: "akatsuki-cloud", modules: true, script: cf.script.code, compatibilityDate: cf.script.meta.compatibility_date, d1Databases: { [bind.find((b) => b.type === "d1").name]: "d1" }, ...(chrome ? { serviceBindings: { [bind.find((b) => b.type === "browser").name]: { name: "chrome", entrypoint: "Browser" } } } : {}), workflows: { [bind.find((b) => b.type === "workflow").name]: { name: cf.flow.name, className: cf.flow.class_name } }, bindings: plain }, ...(chrome ? [C.worker(CP)] : [])], handleRuntimeStdio: () => {} })); await mf.ready; cf.deploys++;
}
async function cloudflare(q, s, raw, url) {
  if (q.headers.authorization !== "Bearer cf-good") return no(s, q.headers.authorization?.startsWith("Bearer cf-") ? 401 : 400, 6003, "Invalid request headers"); const p = url.pathname.replace("/client/v4", ""); const m = q.method; cf.log.push(`${m} ${p}`); const j = () => JSON.parse(raw.toString() || "null");
  if (p === "/accounts") return good(s, [{ id: A, name: "Test account" }]); const R = `/accounts/${A}`; if (!p.startsWith(R)) return no(s, 403, 10000, "Authentication error"); const r = p.slice(R.length);
  if (r === "/workers/scripts") return good(s, cf.script ? [{ id: "akatsuki-cloud" }] : []);
  if (r === "/d1/database") { if (m === "GET") return good(s, cf.db ? [cf.db] : []); if (cf.db) return no(s, 400, 7502, "A database with that name already exists"); cf.db = { uuid: "db-1", name: j().name }; return good(s, cf.db); }
  if (r === "/d1/database/db-1" && m === "DELETE") { cf.db = null; return good(s, null); }
  if (r === "/workers/subdomain") { if (m === "GET") return cf.sub ? good(s, { subdomain: cf.sub }) : no(s, 404, 10007, "There is no subdomain"); cf.sub = j().subdomain; return good(s, { subdomain: cf.sub }); }
  if (r === "/workers/scripts/akatsuki-cloud" && m === "PUT") {
    let f; try { f = await new Response(raw, { headers: { "content-type": q.headers["content-type"] } }).formData(); } catch (e) { return no(s, 400, 10021, "The form cannot be read: " + e.message); }
    const meta = JSON.parse(await (typeof f.get("metadata") === "string" ? f.get("metadata") : f.get("metadata").text())); const part = f.get(meta.main_module); if (!part || part.type !== "application/javascript+module") return no(s, 400, 10021, "The main module is missing or has the wrong type " + part?.type);
    const b = meta.bindings; for (const t of ["d1", "workflow", "ai", "browser", "secret_text"]) if (!b.some((x) => x.type === t)) return no(s, 400, 10021, "No binding " + t); if (b.find((x) => x.type === "d1").id !== cf.db?.uuid) return no(s, 400, 10021, "Unknown database"); if (b.some((x) => x.type === "plain_text" && /gh-good|ai-key/.test(x.text))) return no(s, 400, 1, "A key was sent as plain text"); if (b.some((x) => String(x.text).includes("cf-good"))) return no(s, 400, 1, "The Cloudflare key was put into the cloud");
    cf.script = { code: await part.text(), meta }; await deploy(); return good(s, { id: "akatsuki-cloud" });
  }
  if (r === "/workers/scripts/akatsuki-cloud" && m === "DELETE") { cf.script = null; await mf?.dispose(); mf = null; return good(s, null); }
  if (r === "/workflows/akatsuki-mission") { if (m === "DELETE") { cf.flow = null; return good(s, null); } if (!cf.script) return no(s, 404, 10007, "This Worker does not exist"); const same = cf.flow; cf.flow = { name: "akatsuki-mission", ...j() }; if (!same) await deploy(); return good(s, cf.flow); }
  if (r === "/workers/scripts/akatsuki-cloud/schedules") { cf.cron = j(); return good(s, { schedules: cf.cron }); }
  if (r === "/workers/scripts/akatsuki-cloud/subdomain") { cf.open = j().enabled; return good(s, j()); }
  return no(s, 404, 7003, "Could not route to " + p);
}
const srv = http.createServer(async (q, s) => {
  try {
    const parts = []; for await (const c of q) parts.push(c); const raw = Buffer.concat(parts); const url = new URL(q.url, "http://x");
    if (url.pathname === "/_facts") { const f = (b) => Object.fromEntries(Object.entries(g.at(b)).map(([k, v]) => [k, v.length])); return J(s, 200, { asked, deploys: cf.deploys, cron: cf.cron, sub: cf.sub, left: { db: !!cf.db, script: !!cf.script, flow: !!cf.flow }, refs: Object.keys(g.refs), trees: Object.fromEntries(Object.keys(g.refs).map((r) => [r, f(r)])), runs: g.runs.map((r) => ({ ref: r.head_branch, conclusion: r.conclusion, status: r.status })), pulls: g.pulls.map((x) => ({ head: x.head, base: x.base, merged: x.merged })), systems: talk }); }
    if (url.pathname === "/_public") { g.private = false; return J(s, 200, {}); }
    if (url.pathname === "/_end") { g.end(); await mf?.dispose(); await chrome?.end(); J(s, 200, {}); setTimeout(() => process.exit(0), 100); return; }
    if (url.pathname === "/ai/models") return J(s, 200, { data: [{ id: "scripted" }] });
    if (url.pathname.startsWith("/ai/")) { if (q.headers.authorization !== "Bearer ai-key-1234") return J(s, 401, { error: { message: "bad key" } }); const b = JSON.parse(raw); asked++; talk.push(String(b.messages[0].content).slice(0, 3000)); const text = say(b.messages.at(-1).content, b.messages); await new Promise((r) => setTimeout(r, text.includes('"browser"') || text.startsWith("The page explains") ? 6000 : slow)); return J(s, 200, { choices: [{ message: { content: text }, finish_reason: "stop" }], usage: { total_tokens: 100 } }); }
    if (url.pathname.startsWith("/client/v4")) return await cloudflare(q, s, raw, url);
    const r = await g.handle(q.method, q.url, raw.length ? JSON.parse(raw) : null, q.headers); s.writeHead(r.status, r.headers); s.end(r.body);
  } catch (e) { console.log("stand-in error", q.method, q.url, e.stack); J(s, 500, { message: e.message }); }
}).listen(P, "127.0.0.1", () => console.log("ready", P)); setTimeout(async () => { g.end(); await mf?.dispose(); await chrome?.end(); process.exit(0); }, 300000);
