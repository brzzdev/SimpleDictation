"""Usage: app_server.py <Codex home> <model> <runs>
Delay with Codex already running: one app-server process, a fresh thread per request, one at a time."""
import json
import os
import subprocess
import sys
import time
from pathlib import Path

home, model, runs = sys.argv[1], sys.argv[2], int(sys.argv[3])
here = Path(__file__).parent
prompt, message = [part.strip() for part in (here / "prompt.txt").read_text().split("=====")]
passage = next(json.loads(line)["output"] for line in open(here / "results/rules.jsonl") if '"passage"' in line)
for index, name in enumerate(["/tackle", "DeepL", "foregroundColor"]):
    passage = passage.replace(name, f"CODE{index + 1}")
texts = {"sentence": "We watched a TV program about otters.", "passage": passage}
server = subprocess.Popen(["codex", "app-server"], env={**os.environ, "CODEX_HOME": home}, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
counter = 0


def send(method, params, notify=False):
    global counter
    body = {"method": method, "params": params}
    if not notify:
        counter += 1
        body["id"] = counter
    server.stdin.write(json.dumps(body) + "\n")
    return counter


def read(until):
    for line in server.stdout:
        event = json.loads(line)
        if "error" in event:
            raise SystemExit(line[:500])
        if until(event):
            return event
    raise SystemExit("app-server stopped")


first = send("initialize", {"clientInfo": {"name": "clean-up-bench", "title": "Clean-Up bench", "version": "0"}})
read(lambda event: event.get("id") == first)
send("initialized", {}, notify=True)
schema = {"type": "object", "properties": {"text": {"type": "string"}}, "required": ["text"], "additionalProperties": False}
for run in range(1, runs + 1):
    for name, text in texts.items():
        request = send("thread/start", {"model": model, "baseInstructions": prompt, "ephemeral": True,
                                        "cwd": home + "/../empty", "sandbox": "read-only", "approvalPolicy": "never"})
        thread = read(lambda event: event.get("id") == request)["result"]["thread"]["id"]
        start, reply, seconds = time.monotonic(), None, None
        send("turn/start", {"threadId": thread, "effort": "none", "outputSchema": schema,
                            "input": [{"type": "text", "text": message.replace("{text}", text)}]})
        while (event := read(lambda event: event.get("method") in ("item/completed", "turn/completed")))["method"] != "turn/completed":
            if event["params"]["item"]["type"] == "agentMessage":
                reply, seconds = event["params"]["item"]["text"], time.monotonic() - start
        print(json.dumps({"model": model, "text": name, "run": run, "status": event["params"]["turn"]["status"],
                          "seconds": seconds, "output": reply and json.loads(reply)["text"]}, ensure_ascii=False), flush=True)
server.terminate()
