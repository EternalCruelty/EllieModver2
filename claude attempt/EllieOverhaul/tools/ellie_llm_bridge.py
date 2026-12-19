#!/usr/bin/env python3
"""Ellie Overhaul <-> llama server bridge.

Project Zomboid's Lua can't send HTTP POST requests, so the mod writes requests to files in Zomboid/Lua/ and this
script forwards them to your local llama server (llama.cpp's llama-server, or anything OpenAI-compatible that serves
/v1/chat/completions), then writes the answer back. Standard library only, no installs.

Usage:   python ellie_llm_bridge.py [--dir "C:/Users/you/Zomboid/Lua"]
Leave it running while you play. The mod's F5 window shows whether it can see this script.
"""
import argparse
import json
import hashlib
import os
import sys
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

CONFIG, STATUS, REQ, RESP = "EllieLLM_config.txt", "EllieLLM_status.txt", "EllieLLM_req.txt", "EllieLLM_resp.txt"
CHAT_HISTORY = "EllieLLM_chat_history.json"
MAX_CHAT_MESSAGES = 41  # system prompt plus the most recent 20 user/assistant pairs
DEFAULT_ENDPOINT = "http://localhost:11434"


def read_kv(path):
    try:
        text = Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return {}
    kv = {}
    for line in text.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            kv[k.strip()] = v
    return kv


def write_atomic(path, text):
    tmp = Path(str(path) + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)


def escape(s):
    return s.replace("\\", "\\\\").replace("\r", "").replace("\n", "\\n")


def unescape(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            out.append("\n" if s[i + 1] == "n" else s[i + 1])
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def normalize(endpoint):
    e = (endpoint or "").strip() or DEFAULT_ENDPOINT
    if "://" not in e:
        e = "http://" + e
    e = e.rstrip("/")
    for suffix in ("/v1/chat/completions", "/v1"):
        if e.endswith(suffix):
            e = e[: -len(suffix)]
    return e.rstrip("/")


def http(method, url, body=None, timeout=5):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as e:
        detail = e.read().decode("utf-8", errors="replace")
        raise RuntimeError("HTTP %s from Ollama: %s" % (e.code, detail[:500])) from e


def check_server(base):
    """-> (connected, model, error)"""
    try:
        j = json.loads(http("GET", base + "/v1/models"))
        model = ""
        if isinstance(j.get("data"), list) and j["data"]:
            model = str(j["data"][0].get("id", ""))
        return True, model, ""
    except Exception as first:
        try:
            http("GET", base + "/health")
            return True, "", ""
        except Exception as second:
            return False, "", str(second or first).replace("\n", " ")[:120]


def chat(base, model, messages, max_tokens, temperature):
    payload = {
        "model": model or "local",
        "messages": messages,
        "max_tokens": max_tokens,
        "temperature": temperature,
        # Ollama's OpenAI-compatible endpoint uses this field to disable
        # reasoning for thinking-capable models such as Qwen3.5.
        "reasoning_effort": "none",
        "stream": False,
    }
    j = json.loads(http("POST", base + "/v1/chat/completions", payload, timeout=300))
    return j["choices"][0]["message"]["content"]


def load_chat_history(path):
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def save_chat_history(path, history):
    write_atomic(path, json.dumps(history, ensure_ascii=False, separators=(",", ":")))


def handle_request(lua_dir, req, cfg):
    rid = req.get("id", "")
    try:
        base = normalize(cfg.get("endpoint"))
        model = cfg.get("model", "local") or "local"
        # "local" is the UI's auto-detect sentinel, not usually a real API model id.
        # Use the id reported by /v1/models when auto-detect is selected.
        request_model = cfg.get("detected_model", "") if model == "local" else model
        request_model = request_model or model
        max_tokens = int(float(req.get("max_tokens", "220")))
        temperature = float(req.get("temperature", "0.9"))

        if req.get("chat") == "1":
            # Same endpoint/model/conversation id reuses the saved conversation.
            model_identity = cfg.get("detected_model", "") if model == "local" else model
            identity = "\n".join((base, model_identity or model, req.get("conversation", "ellie-main")))
            key = hashlib.sha256(identity.encode("utf-8")).hexdigest()
            history_path = lua_dir / CHAT_HISTORY
            history = load_chat_history(history_path)
            messages = history.get(key)
            if not isinstance(messages, list) or not messages or messages[0].get("role") != "system":
                messages = [{"role": "system", "content": unescape(req.get("system", ""))}]
            candidate = list(messages) + [{"role": "user", "content": unescape(req.get("user", ""))}]
            answer = chat(base, request_model, candidate, max_tokens, temperature).strip()
            candidate.append({"role": "assistant", "content": answer})
            # Preserve the system instruction and cap the stored conversation at 20 recent pairs.
            if len(candidate) > MAX_CHAT_MESSAGES:
                candidate = [candidate[0]] + candidate[-(MAX_CHAT_MESSAGES - 1):]
            history[key] = candidate
            save_chat_history(history_path, history)
            text_value = answer
        else:
            text_value = chat(base, request_model, [
                {"role": "system", "content": unescape(req.get("system", ""))},
                {"role": "user", "content": unescape(req.get("user", ""))},
            ], max_tokens, temperature)
        out = "id=%s\nok=1\ntext=%s\nend=1\n" % (rid, escape(text_value.strip()))
    except Exception as e:  # report every failure back to the game
        print("[%s] Request %s failed: %s" % (time.strftime("%H:%M:%S"), rid, e), flush=True)
        out = "id=%s\nok=0\nerror=%s\nend=1\n" % (rid, escape(str(e))[:200])
    write_atomic(lua_dir / RESP, out)
    if out.startswith("id=%s\nok=1" % rid):
        print("[%s] Request %s completed successfully" % (time.strftime("%H:%M:%S"), rid), flush=True)


def main():
    default_dir = Path(os.environ.get("ZOMBOID_LUA") or (Path.home() / "Zomboid" / "Lua"))
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dir", default=str(default_dir), help="Zomboid/Lua folder (default: %(default)s)")
    args = ap.parse_args()
    lua_dir = Path(args.dir)
    lua_dir.mkdir(parents=True, exist_ok=True)
    print("Ellie LLM bridge running. Watching", lua_dir, flush=True)

    beat, last_check, last_endpoint = 0, 0.0, None
    connected, model, error = False, "", ""
    last_req, busy = None, threading.Event()
    last_status = 0.0

    while True:
        now = time.time()
        cfg = read_kv(lua_dir / CONFIG)
        raw_endpoint = cfg.get("endpoint", DEFAULT_ENDPOINT)
        if raw_endpoint != last_endpoint or now - last_check > 5:
            connected, model, error = check_server(normalize(raw_endpoint))
            last_endpoint, last_check = raw_endpoint, now
            print("[%s] %s -> %s %s" % (time.strftime("%H:%M:%S"), normalize(raw_endpoint),
                  "connected" if connected else "UNREACHABLE", model or error), flush=True)
            last_status = 0.0  # publish right away

        req = read_kv(lua_dir / REQ)
        if req.get("end") == "1" and req.get("id") and req["id"] != last_req and not busy.is_set():
            last_req = req["id"]
            busy.set()
            print("[%s] Received request %s (chat=%s, model=%s)" % (
                time.strftime("%H:%M:%S"), req["id"], req.get("chat", "0"), cfg.get("model", "local")), flush=True)

            def work(r=req, c=dict(cfg)):
                c["detected_model"] = model
                started = time.monotonic()
                try:
                    handle_request(lua_dir, r, c)
                except Exception as e:
                    print("[%s] Unexpected worker error for %s: %s" % (time.strftime("%H:%M:%S"), r.get("id", "?"), e), flush=True)
                finally:
                    print("[%s] Request %s finished in %.1f seconds" % (
                        time.strftime("%H:%M:%S"), r.get("id", "?"), time.monotonic() - started), flush=True)
                    busy.clear()

            threading.Thread(target=work, daemon=True).start()

        if now - last_status >= 1.0:
            beat += 1
            status = "beat=%d\nconnected=%d\nendpoint=%s\nmodel=%s\nerror=%s\n" % (
                beat, 1 if connected else 0, raw_endpoint, model, error)
            try:
                write_atomic(lua_dir / STATUS, status)
            except OSError as e:
                print("could not write status:", e, file=sys.stderr)
            last_status = now
        time.sleep(0.25)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("bye")
