// A stand-in for the parts of GitHub's API the engine uses. Commits, trees and branches behave like the real ones, and a pushed test
// round really is unpacked into an empty folder and really runs check.sh there. Only for tests on this PC: it proves the engine, not GitHub.
import { createHash } from "node:crypto";
import { spawn, spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync, rmSync, readFileSync, readdirSync, existsSync } from "node:fs";
import { join, dirname, resolve } from "node:path";
import { deflateRawSync, crc32 } from "node:zlib";
const sha = (s) => createHash("sha1").update(s).digest("hex");
const skip = /\[(skip ci|ci skip)\]/;

// A fresh working folder for one test. Old ones are removed when nothing holds them any more.
export function fresh(name) { const dir = resolve(import.meta.dirname, "../../.tmp/cloud"); mkdirSync(dir, { recursive: true }); for (const f of readdirSync(dir)) if (f.startsWith(name + "-")) try { rmSync(join(dir, f), { recursive: true, force: true, maxRetries: 3 }); } catch {} const w = join(dir, name + "-" + Date.now()); mkdirSync(w); return w; }

export function zip(files) {
  const out = [], dir = []; let at = 0;
  for (const [name, body] of files) { const n = Buffer.from(name), z = deflateRawSync(body), h = Buffer.alloc(30), c = Buffer.alloc(46), crc = crc32(body);
    h.writeUInt32LE(0x04034b50, 0); h.writeUInt16LE(20, 4); h.writeUInt16LE(8, 8); h.writeUInt32LE(crc, 14); h.writeUInt32LE(z.length, 18); h.writeUInt32LE(body.length, 22); h.writeUInt16LE(n.length, 26); out.push(h, n, z);
    c.writeUInt32LE(0x02014b50, 0); c.writeUInt16LE(20, 4); c.writeUInt16LE(20, 6); c.writeUInt16LE(8, 10); c.writeUInt32LE(crc, 16); c.writeUInt32LE(z.length, 20); c.writeUInt32LE(body.length, 24); c.writeUInt16LE(n.length, 28); c.writeUInt32LE(at, 42); dir.push(c, n); at += 30 + n.length + z.length; }
  const d = Buffer.concat(dir), e = Buffer.alloc(22); e.writeUInt32LE(0x06054b50, 0); e.writeUInt16LE(files.length, 8); e.writeUInt16LE(files.length, 10); e.writeUInt32LE(d.length, 12); e.writeUInt32LE(at, 16); return Buffer.concat([...out, d, e]);
}
export class GitHub {
  constructor({ work, token = "github_pat_test", base = "http://gh.test", runner = null }) { Object.assign(this, { work, token, base, runner, refs: {}, commits: {}, trees: {}, blobs: {}, runs: [], pulls: [], calls: [], files: {}, minutes: 0, bad: 0, kids: new Set() }); }
  end() { for (const k of this.kids) spawnSync("taskkill", ["/PID", String(k), "/T", "/F"]); }
  repo(full, isPrivate = true) { this.full = full; this.private = isPrivate; return this; }
  tree(files) { const id = sha("t" + JSON.stringify(Object.entries(files).sort())); this.trees[id] = files; return id; }
  commit(tree, message, parents) { const id = sha("c" + tree + message + parents.join() + Object.keys(this.commits).length); this.commits[id] = { tree, message, parents, at: new Date().toISOString() }; return id; }
  at(ref) { return this.trees[this.commits[this.refs[ref]]?.tree] || {}; }
  push(ref, id) { this.refs[ref] = id; const files = this.trees[this.commits[id].tree]; if (ref.startsWith("akatsuki/") && !skip.test(this.commits[id].message) && files[".github/workflows/akatsuki.yml"]) this.start(ref, id, files); }
  start(ref, id, files) {
    const run = { id: 9000 + this.runs.length, head_sha: id, head_branch: ref, status: "in_progress", conclusion: null, html_url: `https://github.com/${this.full}/actions/runs/${9000 + this.runs.length}`, started_at: new Date().toISOString(), log: "" }; this.runs.push(run);
    const dir = resolve(this.work, "run-" + run.id); rmSync(dir, { recursive: true, force: true }); for (const [p, b] of Object.entries(files)) { const f = join(dir, p); mkdirSync(dirname(f), { recursive: true }); writeFileSync(f, b); }
    const end = (code) => { run.status = "completed"; run.conclusion = code === 0 ? "success" : "failure"; run.completed_at = new Date().toISOString(); this.minutes += Math.ceil(Math.max(1, (Date.parse(run.completed_at) - Date.parse(run.started_at)) / 1000) / 60); };
    if (this.runner) { run.log = this.runner(files, run, this); return end(run.log.includes('"ok":true') ? 0 : 1); }
    const p = spawn(process.env.BASH_EXE || "C:/Program Files/Git/bin/bash.exe", [".github/akatsuki/check.sh"], { cwd: dir, env: { ...process.env, PY: (this.py ??= spawnSync("python", ["-c", "import sys; print(sys.executable)"]).stdout.toString().trim().replaceAll("\\", "/")), CHROME: process.env.CHROME || "C:/Program Files/Google/Chrome/Application/chrome.exe", PORT: String(18000 + run.id) } }); this.kids.add(p.pid); p.on("close", () => this.kids.delete(p.pid)); p.stdout.on("data", (d) => (run.log += d)); p.stderr.on("data", (d) => (run.log += d));
    p.on("close", (c) => { run.log = run.log.split("\n").map((l) => `${new Date().toISOString()} ${l}`).join("\n"); run.dir = join(dir, "akatsuki-out"); end(c); });
  }
  async handle(method, url, body, headers = {}) {
    const u = new URL(url, this.base); const p = decodeURIComponent(u.pathname); this.calls.push(`${method} ${p}`); const J = (s, j, h = {}) => ({ status: s, body: JSON.stringify(j), headers: { "content-type": "application/json", ...h } });
    if (p.startsWith("/_store/")) { if (headers.authorization) return J(400, { message: "the key was sent to the storage host" }); const [, , kind, id] = p.split("/"); const r = this.runs.find((x) => x.id == id); if (kind === "log") return { status: 200, body: r.log, headers: {} }; const files = []; const walk = (d, pre) => { for (const e of readdirSync(d, { withFileTypes: true })) e.isDirectory() ? walk(join(d, e.name), pre + e.name + "/") : files.push([pre + e.name, readFileSync(join(d, e.name))]); }; if (r.dir && existsSync(r.dir)) walk(r.dir, ""); return { status: 200, body: zip(files), headers: { "content-type": "application/zip" } }; }
    if (headers.authorization !== "Bearer " + this.token) return J(401, { message: "Bad credentials" }); if (this.bad > 0) { this.bad--; return J(502, { message: "Server Error" }); }
    const exp = { "github-authentication-token-expiration": new Date(Date.now() + 90 * 864e5).toISOString().slice(0, 19).replace("T", " ") + " UTC" };
    if (p === "/user") return J(200, { login: this.full.split("/")[0] }, exp); if (p.startsWith("/user/repos")) return J(200, [{ full_name: this.full, private: this.private, permissions: { push: true }, default_branch: "main" }], exp);
    if (/^\/users\/[^/]+\/settings\/billing\/usage/.test(p)) return J(200, { usageItems: [{ product: "actions", sku: "Actions Linux", quantity: this.minutes, unitType: "minutes", grossAmount: this.minutes * 0.006, netAmount: 0 }] });
    const R = `/repos/${this.full}`; if (!p.startsWith(R)) return J(404, { message: "Not Found" }); const q = p.slice(R.length); const empty = !Object.keys(this.commits).length; let m;
    if (q === "") return J(200, { full_name: this.full, private: this.private, permissions: { push: true }, default_branch: "main", size: empty ? 0 : 1 }, exp); if (q === "/branches") return J(200, Object.keys(this.refs).map((name) => ({ name })));
    if ((m = q.match(/^\/contents\/(.+)$/))) { if (method === "PUT") { const id = this.commit(this.tree({ ...this.at("main"), [m[1]]: Buffer.from(body.content, "base64").toString() }), body.message, []); this.refs.main = id; return J(201, {}); } const f = this.at(u.searchParams.get("ref") || "main")[m[1]]; return f === undefined ? J(404, { message: "Not Found" }) : J(200, { encoding: "base64", size: f.length, content: Buffer.from(f).toString("base64").replace(/(.{60})/g, "$1\n") }); }
    if (empty) return J(409, { message: "Git Repository is empty." });
    if ((m = q.match(/^\/git\/ref\/heads\/(.+)$/))) return this.refs[m[1]] ? J(200, { object: { sha: this.refs[m[1]] } }) : J(404, { message: "Not Found" });
    if (q === "/git/refs" && method === "POST") { const n = body.ref.replace("refs/heads/", ""); if (this.refs[n]) return J(422, { message: "Reference already exists" }); this.push(n, body.sha); return J(201, {}); }
    if ((m = q.match(/^\/git\/refs\/heads\/(.+)$/)) && method === "PATCH") { if (!this.commits[body.sha].parents.includes(this.refs[m[1]])) return J(422, { message: "Update is not a fast forward" }); this.push(m[1], body.sha); return J(200, {}); }
    if (q === "/git/blobs") { const id = sha("b" + body.content); this.blobs[id] = Buffer.from(body.content, body.encoding === "base64" ? "base64" : "utf8"); return J(201, { sha: id }); }
    if (q === "/git/trees") { const f = body.base_tree ? { ...this.trees[body.base_tree] } : {}; for (const t of body.tree) f[t.path] = t.sha ? this.blobs[t.sha] : t.content; return J(201, { sha: this.tree(f) }); }
    if ((m = q.match(/^\/git\/trees\/(.+)$/))) return this.refs[m[1]] ? J(200, { tree: Object.keys(this.at(m[1])).map((path) => ({ path, type: "blob" })) }) : J(404, {});
    if (q === "/git/commits") return J(201, { sha: this.commit(body.tree, body.message, body.parents) }); if ((m = q.match(/^\/git\/commits\/(.+)$/))) { const c = this.commits[m[1]]; return J(200, { sha: m[1], message: c.message, tree: { sha: c.tree } }); }
    if (q === "/actions/runs") return J(200, { workflow_runs: this.runs.filter((r) => r.head_sha === u.searchParams.get("head_sha")).map(({ log, dir, ...r }) => r) });
    if ((m = q.match(/^\/actions\/runs\/(\d+)\/(\w+)$/))) { const r = this.runs.find((x) => x.id == m[1]); if (m[2] === "jobs") return J(200, { jobs: [{ id: r.id, started_at: r.started_at, completed_at: r.completed_at, steps: [] }] }); if (m[2] === "artifacts") return J(200, { artifacts: [{ id: r.id, name: "akatsuki-report" }] }); r.status = "completed"; r.conclusion = "cancelled"; return J(202, {}); }
    if ((m = q.match(/^\/actions\/jobs\/(\d+)\/logs$/))) return { status: 302, body: "", headers: { location: `${this.base}/_store/log/${m[1]}` } }; if ((m = q.match(/^\/actions\/artifacts\/(\d+)\/zip$/))) return { status: 302, body: "", headers: { location: `${this.base}/_store/zip/${m[1]}` } };
    if (q === "/pulls" && method === "POST") { const n = { number: this.pulls.length + 1, html_url: `https://github.com/${this.full}/pull/${this.pulls.length + 1}`, ...body, merged: false }; this.pulls.push(n); return J(201, n); } if (q === "/pulls") return J(200, this.pulls);
    return J(404, { message: "Not Found: " + q });
  }
}
