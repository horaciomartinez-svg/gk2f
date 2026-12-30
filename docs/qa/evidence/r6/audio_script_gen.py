#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Genera un SFX con OpenRouter POST /api/v1/audio/speech (bytedance-seed/seed-audio-1-5).

Uso:
  python gen_audio.py --id cavalry_charge_loop --prompt-file prompts.json --out raw/cavalry_charge_loop.pcm [--format pcm|mp3]

Lee la clave de C:\\Users\\horac\\.ohmygame\\provider-keys.json (campo openrouter).
NUNCA imprime ni escribe la clave. Registra usage antes/después en gen_ledger.jsonl.
"""
import argparse
import datetime
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

KEY_FILE = r"C:\Users\horac\.ohmygame\provider-keys.json"
BASE = "https://openrouter.ai/api/v1"
MODEL = "bytedance-seed/seed-audio-1-5"
HERE = os.path.dirname(os.path.abspath(__file__))
LEDGER = os.path.join(HERE, "gen_ledger.jsonl")


def key():
    with open(KEY_FILE, encoding="utf-8") as f:
        return json.load(f)["openrouter"]


def get_usage(k):
    req = urllib.request.Request(BASE + "/key", headers={
        "Authorization": "Bearer " + k, "Accept": "application/json",
        "User-Agent": "gk2f-r6-audio/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        d = json.loads(r.read().decode("utf-8", "replace"))
    return float(d["data"]["usage"])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--id", required=True)
    ap.add_argument("--prompt-file", default=os.path.join(HERE, "prompts.json"))
    ap.add_argument("--out", required=True)
    ap.add_argument("--format", default="pcm", choices=["pcm", "mp3"])
    ap.add_argument("--voice", default=None)
    ap.add_argument("--model", default=MODEL)
    ap.add_argument("--prompt-override", default=None)
    args = ap.parse_args()

    prompts = json.load(open(args.prompt_file, encoding="utf-8"))
    prompt = args.prompt_override if args.prompt_override is not None else prompts[args.id]
    k = key()
    before = get_usage(k)
    body = {"model": args.model, "input": prompt}
    if args.format == "mp3":
        body["response_format"] = "mp3"
    if args.voice:
        body["voice"] = args.voice
    req = urllib.request.Request(BASE + "/audio/speech", data=json.dumps(body).encode("utf-8"), headers={
        "Authorization": "Bearer " + k, "Content-Type": "application/json",
        "Accept": "*/*", "User-Agent": "gk2f-r6-audio/1.0"}, method="POST")
    t0 = time.time()
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            ctype = r.headers.get("Content-Type", "")
            data = r.read()
    except urllib.error.HTTPError as e:
        print("HTTP ERROR", e.code, e.read().decode("utf-8", "replace")[:2000])
        sys.exit(2)
    elapsed = time.time() - t0
    if not data:
        print("EMPTY RESPONSE", ctype)
        sys.exit(3)
    out = args.out if os.path.isabs(args.out) else os.path.join(HERE, args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "wb") as f:
        f.write(data)
    time.sleep(2.0)
    after = get_usage(k)
    rec = {
        "id": args.id, "model": args.model, "endpoint": BASE + "/audio/speech",
        "prompt": prompt, "format_requested": args.format, "content_type": ctype,
        "raw_path": out, "raw_bytes": len(data),
        "raw_sha256": hashlib.sha256(data).hexdigest(),
        "elapsed_s": round(elapsed, 2),
        "usage_before": before, "usage_after": after,
        "usage_delta_usd": round(after - before, 6),
        "created_utc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    with open(LEDGER, "a", encoding="utf-8") as f:
        f.write(json.dumps(rec, ensure_ascii=False) + "\n")
    print(json.dumps({k: rec[k] for k in ("id", "raw_bytes", "content_type", "elapsed_s", "usage_before", "usage_after", "usage_delta_usd", "raw_path")}, ensure_ascii=False))


if __name__ == "__main__":
    main()
