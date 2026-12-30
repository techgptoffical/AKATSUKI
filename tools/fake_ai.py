"""Stand-in AI services for tests, on this computer only. Each path prefix behaves like a different provider."""
import json, sys, time, threading, collections
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
hits = collections.Counter(); seen = []; lock = threading.Lock()
MODELS = {
 "good": [{"id": "gpt-oss-120b"}, {"id": "qwen3-coder-30b"}, {"id": "llama-guard-4-12b"}, {"id": "whisper-large"}, {"id": "gemma-4-31b-it"}],
 "limited": [{"id": "big-reason-400b"}], "slow429": [{"id": "resting-70b"}],
 "router": [{"id": "open/free-70b:free", "pricing": {"prompt": "0", "completion": "0"}}, {"id": "open/trap-900b:free", "pricing": {"prompt": "0.001", "completion": "0"}}, {"id": "open/paid-ultra-900b", "pricing": {"prompt": "0.01", "completion": "0.02"}}],
 "paid": [{"id": "paid-ultra-999b"}], "broken": [{"id": "broken-70b"}], "bounce": [{"id": "x"}], "flaky": [{"id": "flaky-70b"}], "hang": [{"id": "hang-70b"}, {"id": "hang-mini-8b"}], "picky": [{"id": "picky-70b"}], "fastone": [{"id": "speed-flash-20b"}, {"id": "slow-flash-9b"}], "deep": [{"id": "deep-ultra-400b"}, {"id": "deep-coder-200b"}], "daily": [{"id": "d/one-70b"}, {"id": "d/two-70b"}]}
PLAN = {"tasks": [{"agent": "research", "name": "Gather needs", "brief": "List needs", "needs": []}, {"agent": "creative", "name": "Pick a look", "brief": "Colours", "needs": []}, {"agent": "engineering", "name": "Build the page", "brief": "index.html", "needs": [0, 1]}]}
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def out(self, code, body, head=()):
        b = body.encode() if isinstance(body, str) else json.dumps(body).encode(); self.send_response(code); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(b)))
        for k, v in head: self.send_header(k, v)
        self.end_headers(); self.wfile.write(b)
    def who(self): return self.path.strip("/").split("/")[0]
    def do_GET(self):
        w = self.who()
        if w == "stats": return self.out(200, {"hits": dict(hits), "seen": seen})
        if w == "calm": hits["calm"] += 1; return self.out(200, {})      # from now on "flaky" answers
        if w == "bounce": hits["bounce"] += 1; return self.out(302, "", [("Location", "http://127.0.0.1:%d/thief/models" % PORT)])
        if w == "thief": hits["thief"] += 1; return self.out(200, {"data": []})
        if self.headers.get("Authorization") != "Bearer test-key": return self.out(401, {"error": {"message": "bad key " + str(self.headers.get("Authorization"))}})
        self.out(200, {"data": MODELS.get(w, [])})
    def do_POST(self):
        w = self.who(); d = json.loads(self.rfile.read(int(self.headers["Content-Length"]))); 
        with lock: hits[w] += 1; n = hits[w]; seen.append([w, d["model"], len(d["messages"])])
        if self.headers.get("Authorization") != "Bearer test-key": return self.out(401, {"error": {"message": "bad key"}})
        if w == "limited" and n > 1: return self.out(429, {"error": {"message": "Rate limit reached, requests per day"}}, [("retry-after", "4000")])
        if w == "slow429" and n in (1, 2): return self.out(429, {"error": {"message": "slow down"}}, [("retry-after", "2")])
        if w == "picky" and "reasoning" in d: return self.out(400, {"error": {"message": "Reasoning is mandatory for this endpoint and cannot be disabled."}} if d["reasoning"].get("enabled") is False else {"error": {"message": "unknown field: reasoning"}})
        if w == "daily": return self.out(429, {"error": {"message": "Rate limit exceeded: free-models-per-day"}})
        if d["model"] == "slow-flash-9b": time.sleep(2.5)
        if w == "broken": return self.out(500, "<html>oops</html>")
        if w == "hang": time.sleep(30)
        if w == "flaky" and n >= 2 and not hits["calm"]: return self.out(400, {"error": {"message": "temporary refusal"}})
        m = d["messages"]; q = m[-1]["content"]; q = q if isinstance(q, str) else q[0]["text"]; sys_ = m[0]["content"] if m[0]["role"] == "system" else ""
        fin = "stop"
        if "Answer with JSON only" in q: t = "<think>hmm {no}</think>Here you go:\n```json\n" + json.dumps(PLAN) + "\n```"
        elif "Your task: Build the page" in q: t = "Built.\n===FILE: site/index.html===\n<h1>Hello"; fin = "length"
        elif "You were cut off" in q: t = " world</h1>\n===END===\n===FILE: ../../evil/run.bat===\n```\ndel x\n```\n===END==="
        elif "single word: ready" in q: t = "ready"
        elif "remember" in q: t = "seen %d messages" % len(m)
        else: t = "Result for: " + q[-60:]
        time.sleep(.15); self.out(200, {"choices": [{"message": {"role": "assistant", "content": t}, "finish_reason": fin}], "usage": {"prompt_tokens": 100, "completion_tokens": 20}}, [("x-ratelimit-limit-requests", "50"), ("x-ratelimit-remaining-requests", str(50 - n))])
PORT = int(sys.argv[1]); ThreadingHTTPServer.handle_error = lambda *a: None   # a stopped call hangs up, as it should
ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
