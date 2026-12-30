// A stand-in for Cloudflare's browser binding with the documented methods (browser-run/reference/browser-binding-api), over a real Chrome on this PC.
// Only what the pages show is real: sessions, limits and the live address are made here.
import { spawn } from "node:child_process"; import { mkdtempSync, existsSync, rmSync } from "node:fs"; import { tmpdir } from "node:os"; import { join } from "node:path"; import net from "node:net";
const fetch = globalThis.fetch; const EXE = [process.env.CHROME, "C:/Program Files/Google/Chrome/Application/chrome.exe", "/usr/bin/google-chrome"].find((p) => p && existsSync(p)); export const has = !!EXE;
export async function chrome(port) {
  const dir = mkdtempSync(join(tmpdir(), "chr-")); const p = spawn(EXE, ["--headless=new", `--remote-debugging-port=${port}`, "--remote-allow-origins=*", "--no-first-run", "--window-size=1920,1080", "--user-data-dir=" + dir, "about:blank"], { stdio: "ignore" });
  const J = async (u, method = "GET") => (await fetch(`http://127.0.0.1:${port}/json/${u}`, { method })).json(); const by = Date.now() + 60000; for (;;) { try { await J("version"); break; } catch { if (Date.now() > by) throw new Error("Chrome did not start within 60 seconds"); await new Promise((r) => setTimeout(r, 150)); } }
  // The live address needs its pass, like the real one. Chrome itself knows none, so this door checks it and takes it off.
  const door = net.createServer((a) => { a.on("error", () => {}); a.once("data", (d) => { const t = d.toString("latin1"); if (!t.split("\r\n")[0].includes("?jwt=pass ")) return a.end("HTTP/1.1 403 Forbidden\r\n\r\n"); const b = net.connect(port, "127.0.0.1"); b.on("error", () => a.destroy()); b.write(Buffer.from(t.replace("?jwt=pass", "").replace(/Host: [^\r]+/i, "Host: 127.0.0.1:" + port), "latin1")); a.pipe(b); b.pipe(a); }); }).listen(port + 1, "127.0.0.1");
  const open = new Map(), log = []; let full = false; const page = (x) => ({ id: x.id, type: x.type, url: x.url, title: x.title, webSocketDebuggerUrl: `ws://127.0.0.1:${port + 1}/devtools/page/${x.id}?jwt=pass`, devtoolsFrontendUrl: `https://live.browser.run/ui/view?wss=127.0.0.1:${port + 1}/devtools/page/${x.id}?jwt=pass` });
  const api = {
    async acquire(o = {}) { log.push(["acquire", o]); if (full) throw new Error("Unable to create new browser: code: 429: message: Browser time limit exceeded for today"); const t = await J("new?about:blank", "PUT"); const id = crypto.randomUUID(); open.set(id, t.id); return { sessionId: id, ...(o.targets ? { targets: [page(t)] } : {}) }; },
    async connectSession(id, o = {}) { if (!open.has(id)) throw new Error("Session not found"); return { sessionId: id, webSocket: { fetch: async () => { const w = new WebSocket(`ws://127.0.0.1:${port}/devtools/page/${o.targetId || open.get(id)}`); await new Promise((r, n) => { w.onopen = r; w.onerror = n; }); w.accept = () => {}; return { webSocket: w }; } } }; },
    async closeSession(id) { log.push(["close", id]); const t = open.get(id); if (!t) throw new Error("Session not found"); open.delete(id); await fetch(`http://127.0.0.1:${port}/json/close/${t}`); return "closed"; },
    async getLiveView(id, o) { log.push(["view", o]); return { devtoolsFrontendUrl: page({ id: open.get(id) }).devtoolsFrontendUrl.replace("view?", `view?mode=${o.mode}&`) }; },
    devtools: { async listTargets(id) { if (!open.has(id)) throw new Error("Session not found"); return (await J("list")).filter((t) => t.id === open.get(id)).map(page); } },
  };
  return { api, log, open, limit: (v) => (full = v), end: async () => { door.close(); p.kill(); await new Promise((r) => setTimeout(r, 400)); try { rmSync(dir, { recursive: true, force: true }); } catch {} } };
}

// The same methods as a Worker, for the engine when it really runs in Cloudflare's local runtime. It drives the Chrome that chrome() started.
export const worker = (port) => ({ name: "chrome", modules: true, compatibilityDate: "2026-12-01", script: `
import { WorkerEntrypoint, RpcTarget } from "cloudflare:workers"; const H = "http://127.0.0.1:${port}"; const J = async (u, method = "GET") => (await fetch(H + "/json/" + u, { method })).json(); const open = new Map();
const page = (x) => ({ id: x.id, type: x.type, url: x.url, title: x.title, webSocketDebuggerUrl: "ws://127.0.0.1:${port + 1}/devtools/page/" + x.id + "?jwt=pass", devtoolsFrontendUrl: "https://live.browser.run/ui/view?wss=127.0.0.1:${port + 1}/devtools/page/" + x.id + "?jwt=pass" }); const need = (id) => { if (!open.has(id)) throw new Error("Session not found"); return open.get(id); };
export class Pin extends WorkerEntrypoint { fetch() { return fetch(H + "/devtools/page/" + this.ctx.props.t, { headers: { Upgrade: "websocket" } }); } }
class Dev extends RpcTarget { async listTargets(id) { const t = need(id); return (await J("list")).filter((x) => x.id === t).map(page); } }
export class Browser extends WorkerEntrypoint {
  async acquire(o = {}) { const t = await J("new?about:blank", "PUT"); const id = crypto.randomUUID(); open.set(id, t.id); return { sessionId: id, ...(o.targets ? { targets: [page(t)] } : {}) }; }
  async connectSession(id, o = {}) { return { sessionId: id, webSocket: this.ctx.exports.Pin({ props: { t: o.targetId || need(id) } }) }; }
  async closeSession(id) { const t = need(id); open.delete(id); await fetch(H + "/json/close/" + t); return "closed"; }
  async getLiveView(id, o) { return { devtoolsFrontendUrl: page({ id: need(id) }).devtoolsFrontendUrl.replace("view?", "view?mode=" + o.mode + "&") }; }
  get devtools() { return new Dev(); }
}
export default { fetch: () => new Response("chrome") };` });
