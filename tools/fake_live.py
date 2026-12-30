"""Stand-in for a live speech service, on this computer only: fake_live.py <port> <record.json>. It checks every message strictly against the
documented format, listens for loudness (it understands no speech) and answers with tones. What it saw is written to the record."""
import asyncio, base64, json, math, struct, sys, websockets
SETUP = {"model", "generationConfig", "systemInstruction", "tools", "inputAudioTranscription", "outputAudioTranscription", "contextWindowCompression", "sessionResumption", "realtimeInputConfig"}
rec = {"faults": [], "sessions": [], "cuts": 0, "answers": [], "texts": [], "loud_ms": 0, "ms": 0, "pauses": 0}
SAY = [["mera sponsorship ", "contract dekho aur batao koi dikkat hai kya"], ["aur payment kab ", "milega"], ["ruko"]]
turn = 0; mode = "normal"
def save(): json.dump(rec, open(sys.argv[2], "w", encoding="utf8"), ensure_ascii=False, indent=1)
def bad(t): rec["faults"].append(t); save()
def tone(ms, hz): return b"".join(struct.pack("<h", int(9000 * math.sin(2 * math.pi * hz * i / 24000))) for i in range(24 * ms))
async def serve(ws):
    global turn, mode
    send = lambda d: ws.send(json.dumps(d).encode())          # the real service sends JSON in binary frames
    if ws.request.headers.get("x-goog-api-key") != "live-key-1234": return await ws.close(1007, "API key not valid. Please pass a valid API key.")
    if "live-key" in ws.request.path: bad("the key stands in the address")
    s = json.loads(await ws.recv()).get("setup", {}); extra = set(s) - SETUP
    if extra: bad(f"unknown setup fields {extra}")
    g = s["generationConfig"]; v = g["speechConfig"]["voiceConfig"]["prebuiltVoiceConfig"]["voiceName"]
    if g["responseModalities"] != ["AUDIO"]: bad("modalities")
    names = []
    for t in s.get("tools", [{}])[0].get("functionDeclarations", []):
        names.append(t["name"]); p = t.get("parameters")
        if t.get("behavior") != "NON_BLOCKING" or (p and (p["type"] != "OBJECT" or not all(r in p["properties"] for r in p["required"]))): bad("tool " + t["name"])
    rec["sessions"].append({"voice": v, "language": g["speechConfig"].get("languageCode", ""), "tools": names, "handle": s.get("sessionResumption", {}).get("handle", ""), "system": s["systemInstruction"]["parts"][0]["text"], "model": s["model"]}); save()
    if mode == "quota": return await ws.close(1011, "You exceeded your current quota")
    await send({"setupComplete": {}}); await send({"sessionResumptionUpdate": {"newHandle": "handle-1", "resumable": True}})
    speaking = None; heard = 0; still = 0
    async def speak(text, ms, call=None, end=True):
        try:
            for i in range(0, ms, 200):
                await send({"serverContent": {"modelTurn": {"parts": [{"inlineData": {"mimeType": "audio/pcm;rate=24000", "data": base64.b64encode(tone(200, 220)).decode()}}]}}}); await asyncio.sleep(.02)
            for w in (text[:len(text) // 2], text[len(text) // 2:]): await send({"serverContent": {"outputTranscription": {"text": w}}})
            if call: await send({"toolCall": {"functionCalls": [call]}})
            await asyncio.sleep(ms / 1000 * .9); await send({"serverContent": {"generationComplete": True}}); await send({"serverContent": {"turnComplete": True}, "usageMetadata": {"promptTokenCount": 50, "responseTokenCount": 30, "totalTokenCount": 80}})
        except asyncio.CancelledError: pass
    async for m in ws:
        d = json.loads(m); r = d.get("realtimeInput", {})
        if set(d) - {"realtimeInput", "toolResponse", "clientContent"}: bad(f"unknown message {list(d)}")
        if "audio" in r:
            if r["audio"]["mimeType"] != "audio/pcm;rate=16000": bad("sound type")
            b = base64.b64decode(r["audio"]["data"]); x = struct.unpack("<%dh" % (len(b) // 2), b); ms = len(x) / 16; rms = math.sqrt(sum(i * i for i in x) / len(x)) / 32768; rec["ms"] += ms
            if ms < 20 or ms > 100: bad(f"piece of {ms} ms")
            if rms > .05:
                heard += ms; still = 0; rec["loud_ms"] += ms
                if speaking and not speaking.done() and heard > 80: speaking.cancel(); rec["cuts"] += 1; save(); await send({"serverContent": {"interrupted": True}}); await send({"serverContent": {"turnComplete": True}}); speaking = None
            elif heard:
                still += ms
                if still >= 600:
                    heard = still = 0; said = SAY[min(turn, 2)]; turn += 1
                    for w in said: await send({"serverContent": {"inputTranscription": {"text": w}}})
                    if turn == 1: speaking = asyncio.create_task(speak("Theek hai, main abhi dekhti hoon.", 1200, {"id": "c1", "name": "do_work", "args": {"task": "Read the newest sponsorship contract and list problems"}}))
                    elif turn == 2: speaking = asyncio.create_task(speak("Payment tees din mein milega, aur yeh jawab kaafi lamba hai.", 6000))
        if r.get("audioStreamEnd"): rec["pauses"] += 1
        if "text" in r:
            rec["texts"].append(r["text"]); save()
            if r["text"] == "go away": await send({"goAway": {"timeLeft": "5s"}})
            elif r["text"] == "drop": mode = "quota"; await ws.close(1011, "internal"); return
            elif r["text"] == "hand over": await send({"toolCall": {"functionCalls": [{"id": "h1", "name": "hand_over", "args": {"agent": "research"}}]}})
            elif r["text"].startswith("Introduce"): speaking = asyncio.create_task(speak("Namaste.", 600))
        for f in d.get("toolResponse", {}).get("functionResponses", []):
            if set(f) - {"id", "name", "response", "scheduling"} or f["scheduling"] not in ("WHEN_IDLE", "INTERRUPT", "SILENT"): bad("tool answer")
            rec["answers"].append(f); save()
            if f["id"] == "c1": speaking = asyncio.create_task(speak("Kaam ho gaya. Ek dikkat mili.", 800))
async def main():
    async with websockets.serve(serve, "127.0.0.1", int(sys.argv[1])): save(); await asyncio.Future()
asyncio.run(main())
