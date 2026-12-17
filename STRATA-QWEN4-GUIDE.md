# Strata + Qwen4-35B-A3B — Generic Setup Guide (Linux)

This guide shows how to install, configure, operate, and debug Strata with the
**Qwen4-35B-A3B** model on Linux. The included config file uses the IQ3_XXS GSQ-RCO
quantization, 4 concurrent streams, and 256k context per stream. Every tuning value
is a documented parameter. You can change all of them. This guide makes no claim
that a setting is optimal. Tuning depends on your GPU, your RAM, and your workload.

---

## 1. Install

1. Install Strata on your machine. The install directory must contain
   `control/serve/server.py` and `components/`.
2. Get the model files listed in section 2. Put them in one directory.
3. Edit the config file. Replace the `__MODELS__` and `__STRATA__` placeholders
   with your real paths. Set the vision engine path to your installed engine version.
4. Make the launcher executable: `chmod +x run-strata.sh`.
5. Start the server: `./run-strata.sh`.
6. Make sure that the server answers: `curl http://127.0.0.1:2345/v1/models` must return
   HTTP 200 and the model id `strata/qwen4-35b-a3b`.

## 2. Model files

The config file uses the GSQ-RCO IQ3_XXS quantization. It needs these files:

| File | Purpose |
|---|---|
| `packs/qwen4-35b-a3b-gsq-rco-iq3_xxs/` | The engine pack. Contains `tokenizer/chat_template.jinja`. |
| `trunk40-GSQ-RCO-IQ3_XXS.gguf` | The trunk view: 40 blocks, merged tensors. Used by `--native` and `--native-dense-gguf`. |
| `Qwen4-35B-A3B-engram-BF16.gguf` | The PLE (engram) table. Read at runtime. About 41 GB. |
| `expert-profile-40x256.bin` | Expert routing profile. |
| `Qwen4-35B-A3B-mmproj-BF16.gguf` | Vision projector. |
| `dflash2/qwen4-35b-a3b-dflash2-incoai.q4_0-selq4.pack` | The DFlash2 drafter. |

You build the pack from a published GGUF with the Strata tools:
`qwen4_split_gguf.py --gguf <published> --out trunk40-<QUANT>.gguf`, then
`iq_pack.py --gguf <trunk view> --out packs/<id> --compat-bf16`.
The IQ3_XXS GSQ-RCO build already uses IQ1_M. You do not need `--iq1s-as-iq1m`.

## 3. How Strata serves

- Strata runs a serve server: `control/serve/server.py --engine strata --config <config file> --port 2345`.
- The config file is the source of truth. The desktop app (if you install it) regenerates
  its own instance files and can remove keys such as `parallel`. Start the server directly.
- The server reads the engine arguments at startup only. Config edits take effect after a restart.
- Serve all quantizations under the same model id (`strata/qwen4-35b-a3b`) on the same port.
  Then you can change quantizations without changing any client.
- The API is OpenAI-compatible at `http://127.0.0.1:2345/v1`. It needs no API key if the
  config file has no `api_key`. Remove any `STRATA_API_KEY` env var from the system too.

## 4. Config parameters and fixes

### Zero RAM floor (two parts. You need both.)

1. Set `"env": { "STRATA_RAM_KEEP_GIB": "0" }`. The serve layer otherwise injects an
   8 GiB reservation that keeps RAM free for the system. This is a Windows behavior.
   The value 0 is harmless on Linux.
2. Add `--conversation-cache-min-free-mib 0` to the args.

Strata parks conversations while RAM allows it. The operating system manages the excess.
A nonzero floor causes constant cache evictions. Under multi-stream load, evictions cause
full prompt re-reads.

### Conversation cache

- `--conversation-cache-slots 32` — the default is 4. Set this value higher than the
  stream count, with headroom.
- `--conversation-cache-mib 16384` — an explicit budget keeps the auto-sizer disabled.
- `--conversation-cache-park-gain 2048` — stops the server from rewriting a whole
  snapshot for a few-token growth.
- `--conversation-spill-persist` — the SSD tier survives restarts. Without this flag,
  the tier is process-scoped and dies at stop. Reading back from the SSD tier is much
  faster than re-prefilling a long prompt.

### Memory pressure

- `--kv-resident 32768` — halves the pinned K/V RAM per slot. The values depend on the
  slot size: about 0.9 GiB per slot at 32768, about 1.8 GiB at 65536.
- Each slot is an independent session. N streams use N times `--max-context` of context.
  This config uses 4 times 256k. Size the stream count to your RAM. If a batch does not
  fit, the engine reduces the slot count and shows a warning. The engine does not crash.
- `STRATA_WATCHDOG_S: "900"` — the default of 60 seconds kills the engine on stalls
  during long prefills. The kill leads to a server restart, and queued requests fail
  with the "lost step" error (#481).

### Queue and reasoning

- `max_queue: 100` — the pending-request cap on the server side. Admission equals the
  batch size plus `max_queue`.
- `reasoning_budget_tokens: 4096` — the default thinking budget. At the budget, the
  server injects a wrap-up message. Then the model answers, and replies do not end
  mid-thought.

### Speculative decoding

- `--spec N` sets the speculative-decoding depth. It works with the DFlash2 drafter
  (`"drafting": "dflash2"` and `"draft_model"`). The serve layer adds `--draft-conf`
  and `--draft-tap`. The right N and confidence depend on your GPU and workload.
  Start low, for example 4, and tune from the log. The config file uses `--spec 4`.

### Chat template

The server reads `<pack>/tokenizer/chat_template.jinja` at startup. The ponzles Qwen4
Advanced Chat Template (`huggingface.co/ponzles/Qwen4-35B-A3B-Advanced-Chat-Template`)
adds the reasoning-effort ladder. Replace the file in each pack, then restart.
Family detection needs the strings `Reasoning effort is set to` and
`<function={function-name}>`.

## 5. Launch and verify

```bash
chmod +x run-strata.sh
# Edit STRATA_DIR and the placeholder paths in the config file first.
./run-strata.sh
```

Make sure that the start log shows `--conversation-cache-min-free-mib 0` and has no
"RAM free for the system" note.

## 6. Restart procedure

The server owns port 2345 and reads the engine arguments at startup. Do this to apply
config changes:

1. Find the PID that owns the port: `lsof -ti:2345` or `ss -ltnp`.
2. Stop that PID and its children (the engine process and the vision process).
3. Wait until the port is free. Add 10 seconds. Then start the server again.

WARNING: Do not stop processes by command-line pattern. This method can stop your own
shells and other Strata instances.

## 7. Debugging

- **Identical concurrent prompts collide.** The same prompt means the same conversation.
  Strata supersedes the copies, and the streams end empty (`[DONE]`). Use a unique prompt
  per stream in concurrency tests. Real workloads with distinct conversations are unaffected.
- **`lazy_load: true` does not work with a `vision` block.** The two options are mutually
  exclusive. Pick one.
- **The start log shows the real slot count** (`batch windows of up to N sequences`).
  If the engine reduced the slots, trust the log, not the `parallel` key.
- **`GET /props` shows the live template.** The first line of `chat_template` identifies it.
- **If replies stop mid-sentence**, check two things. First, the server log: a clean
  `prompt N ... M generated` line with no watchdog or #481 lines means the request
  completed normally. The model emitted an early end-of-turn token. This is a sampling
  quirk, not a server fault. Do not restart for this. Restart only for real watchdog
  or #481 lines.
- **Windows machines only:** if you see commit-limit warnings, set a fixed-size page file
  (initial size = maximum size). System-managed page files grow on demand, and the engine
  samples only the current allocation. On Linux, keep enough free RAM and swap.

## 8. Watchdogs, stalls, and queues

- **Knob map.** `STRATA_WATCHDOG_S` (engine, default 60): the engine ends itself on no
  progress; 0 disables. `STRATA_WATCHDOG_IO_S` extends it while the file tier still reads.
  `engine_silence_s` (config key, serve side, default 300): the server ends a silent
  engine; 0 waits forever. `STRATA_ENGINE_STALL_S` (serve side, default 90): frozen-engine
  kill AND the threshold at which a "request has waited for a free slot" warning prints;
  0 disables both.
- **Env layering pitfall.** The config `env` block reaches ONLY the engine process.
  Serve-layer knobs read the launcher process environment at import; set them in the
  launcher script or shell, or they silently keep their defaults.
- **Queue.** `max_queue` caps pending admissions above the batch slots. `queue_timeout`
  bounds a queue wait (429 on expiry): upstream validates 0.1..600 s and requires
  `max_queue`; unset means queue forever.
- **Parking is gated on FREE physical RAM**, not on the page file or the cache budget.
  Skipped parking becomes full prompt re-reads next turn. Steady evictions under load
  mean commit or free-RAM pressure: cap other memory consumers (VMs, containers) and
  raise the fixed-size page file / swap.
- **Restart only for a config change.** Before relaunching, check the port is not already
  owned (a concurrent manual restart makes your launch fail and can kill the other server
  mid-start). After relaunch, verify exactly one port owner with the expected command line.
- **Measuring under load.** The pain point at fan-out is time-to-first-token (queue plus
  prefill), not eviction noise. Probe with N concurrent unique cold prompts plus one short
  prompt fired mid-flight, and record client-observed first-token time per request.
  Per-stream decode roughly halves at 8 concurrent streams versus solo. Run-to-run variance
  on a memory-tight box is large: do not conclude from a single probe run.

---

Config file: `strata-qwen4-35b-a3b-iq3xxs-4streams.linux.json` (4 streams, 256k per slot,
all parameters above). Launcher: `run-strata.sh`. — guide by ponzles
