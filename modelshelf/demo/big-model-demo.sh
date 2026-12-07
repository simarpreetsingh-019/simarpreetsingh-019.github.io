#!/bin/zsh
# msh demo: a 30B model on a 16 GB Mac, plus conversation memory that survives a restart.
#
#   Part 1  Qwen3-30B-A3B (11 GB file) does not fit the ~14 GB GPU budget of a 16 GB Mac alongside macOS.
#           Its "expert" weights stay in CPU memory (read from the SSD on demand); only the shared layers
#           go on the GPU. It answers at chat speed.
#   Part 2  The model reads a long document (~4k tokens; FACTS=300 for ~8k). The conversation is saved to disk, the engine
#           is restarted, the conversation is restored, and a follow-up question is answered without
#           re-reading the document.
#
# Needs: Apple silicon Mac, 16 GB RAM or more, llama.cpp (brew install llama.cpp), ~12 GB free disk.
# Runs only on this Mac: the engine listens on 127.0.0.1, nothing is sent anywhere. Stops everything on exit.
#
#   zsh big-model-demo.sh                 # downloads the model (11.8 GB) after asking
#   MODEL=/path/to/model.gguf zsh big-model-demo.sh
set -u
PORT=${PORT:-11897}
URL=https://huggingface.co/unsloth/Qwen3-30B-A3B-Instruct-2507-GGUF/resolve/main/Qwen3-30B-A3B-Instruct-2507-UD-Q2_K_XL.gguf
SHA=762f4cb878317f68c2764c1c83a0e45ef3a9b0a0ebe71972a23c67ce5b08a37b
DIR=${MSH_DEMO_DIR:-$HOME/.cache/msh-demo}
B=$'\e[1m'; D=$'\e[2m'; G=$'\e[32m'; R=$'\e[0m'
say() { print -- "$*"; }
die() { say "error: $*" >&2; exit 1; }

[[ $(uname -sm) = "Darwin arm64" ]] || die "needs an Apple silicon Mac"
command -v llama-server >/dev/null || die "llama.cpp not found. Install it with: brew install llama.cpp"
command -v python3 >/dev/null || die "python3 not found (install Xcode command line tools)"
RAM=$(( $(sysctl -n hw.memsize) / 1073741824 ))
(( RAM >= 16 )) || die "needs 16 GB RAM or more (this Mac has $RAM GB)"
lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1 && die "port $PORT is busy; run with PORT=another-port"
mkdir -p $DIR/slots

# ---- model ----
M=${MODEL:-$(command -v msh >/dev/null && msh path qwen3-30b-a3b 2>/dev/null)}; [[ -f $M ]] || M=$DIR/Qwen3-30B-A3B-Instruct-2507-UD-Q2_K_XL.gguf
if [[ ! -f $M ]]; then
  say "The demo model is Qwen3-30B-A3B-Instruct-2507 (Apache 2.0), 2-bit build by Unsloth: ${B}11.8 GB${R}."
  say "From: $URL"
  say "To:   $M"
  read -q "?Download it now? [y/N] " || { say; exit 0; }; say
  curl -fL --retry 5 -C - -o $M.part $URL || die "download failed (run again to resume)"
  say "Checking the file..."
  [[ $(shasum -a 256 $M.part | cut -d' ' -f1) = $SHA ]] || die "checksum mismatch; delete $M.part and retry"
  mv $M.part $M
fi

# ---- how many layers keep their experts off the GPU (measured on a 16 GB M5: 24 of 48 is fastest) ----
if   (( RAM >= 32 )); then NCMOE=0
elif (( RAM >= 24 )); then NCMOE=12
else NCMOE=24; fi

SP=
stop() { [[ -n $SP ]] && kill $SP 2>/dev/null && wait $SP 2>/dev/null; SP=; }
trap 'stop; exit' INT TERM EXIT
start() {
  llama-server -m $M -ngl 99 --n-cpu-moe $NCMOE -c 16384 -np 1 --jinja --host 127.0.0.1 --port $PORT \
    --slot-save-path $DIR/slots --cache-type-k q8_0 --cache-type-v q8_0 \
    --chat-template-kwargs '{"enable_thinking":false}' > $DIR/server.log 2>&1 &
  SP=$!; local t=$SECONDS
  while ! curl -sf -m 2 http://127.0.0.1:$PORT/health >/dev/null; do
    kill -0 $SP 2>/dev/null || { tail -5 $DIR/server.log; die "engine failed to start (log: $DIR/server.log)"; }
    sleep 1
  done
  say "${D}engine ready in $(( SECONDS - t )) s${R}"
}
api() { python3 -I - "$PORT" "$@" <<'PY'
import json, sys, time, urllib.request
port, mode = sys.argv[1], sys.argv[2]
base = f"http://127.0.0.1:{port}"
DOC = "\n".join(f"Fact {i}: the warehouse in city {i * 7 % 97} stores {i * 13 % 501} crates of item {chr(65 + i % 26)}{i}." for i in range(int(__import__("os").environ.get("FACTS", "150"))))
def post(path, body):
    r = urllib.request.Request(base + path, json.dumps(body).encode(), {"content-type": "application/json"})
    with urllib.request.urlopen(r, timeout=1800) as f: return json.load(f)
def ask(msgs, n, stream=True):
    t0 = time.time(); first = None; text = ""; tim = {}
    r = urllib.request.Request(base + "/v1/chat/completions", json.dumps({"messages": msgs, "max_tokens": n,
        "temperature": 0, "id_slot": 0, "cache_prompt": True, "stream": True, "timings_per_token": True}).encode(),
        {"content-type": "application/json"})
    with urllib.request.urlopen(r, timeout=1800) as f:
        for line in f:
            line = line.decode().strip()
            if not line.startswith("data: ") or line == "data: [DONE]": continue
            d = json.loads(line[6:]); tim = d.get("timings", tim)
            c = (d.get("choices") or [{}])[0].get("delta", {}).get("content") or ""
            if c and first is None: first = time.time() - t0
            text += c
            if stream: print(c, end="", flush=True)
    if stream: print()
    return text, first or 0, time.time() - t0, tim
doc_msgs = lambda q: [{"role": "system", "content": "Answer from the document only, in one short sentence.\n\n" + DOC},
                      {"role": "user", "content": q}]
if mode == "chat":
    _, first, total, t = ask([{"role": "user", "content": "In 4 short bullet points, why do mixture-of-experts models run well on laptops?"}], 160)
    print(f"\033[2mfirst word after {first:.1f} s, writing at {t.get('predicted_per_second', 0):.1f} tokens/s\033[0m")
elif mode == "read":
    text, first, total, t = ask(doc_msgs("How many crates does Fact 123 mention?"), 30)
    print(f"\033[2mread {t.get('prompt_n', 0)} tokens of document, first word after {first:.1f} s\033[0m")
    open(sys.argv[3], "w").write(f"{first:.2f}")
elif mode == "save":
    t = time.time(); d = post("/slots/0?action=save", {"filename": "demo.bin"})
    print(f"\033[2msaved {d.get('n_saved', '?')} tokens of conversation to disk in {time.time() - t:.2f} s\033[0m")
elif mode == "restore":
    t = time.time(); d = post("/slots/0?action=restore", {"filename": "demo.bin"}); rs = time.time() - t
    print(f"\033[2mrestored {d.get('n_restored', '?')} tokens from disk in {rs:.2f} s\033[0m")
    text, first, total, tm = ask(doc_msgs("Which city is in Fact 100?"), 30)
    cold = float(open(sys.argv[3]).read())
    print(f"\033[2mre-read only {tm.get('prompt_n', 0)} new tokens, first word after {first:.1f} s\033[0m")
    print(f"\n\033[1m\033[32mFollow-up answered in {rs + first:.1f} s instead of {cold:.1f} s ({cold / max(rs + first, 0.01):.0f}x faster).\033[0m")
PY
}

say "\n${B}msh demo${R}  ${D}Mac with $RAM GB RAM; model $(( $(stat -f %z $M) / 1000000000 )) GB; experts of $NCMOE of 48 layers kept off the GPU${R}\n"
say "${B}Part 1: a 30B model on this Mac${R}"
start
api chat
say "\n${B}Part 2: conversation memory that survives a restart${R}"
say "Question about a long document (the model has to read all of it):"
api read $DIR/cold.txt
api save
say "Restarting the engine (all memory of the conversation is gone)..."
stop; start
say "Restoring the saved conversation and asking a follow-up:"
api restore $DIR/cold.txt
say "\n${D}Model and saved conversation are in $DIR (delete the folder to free the space).${R}"
