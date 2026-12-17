# strata-qwen4-guide

**Unofficial, community-written guide** for serving Qwen4-35B-A3B with the Strata engine
on Linux. Not affiliated with or endorsed by the Strata team. Always check the official
Strata documentation first; this guide describes observed behavior and may go stale when
Strata updates.

Written against **Strata 0.2.x / engine 0.1.7x** (Linux).

## Contents

| File | What it is |
|---|---|
| `STRATA-QWEN4-GUIDE.md` | The guide: install, configure, launch, restart, debug. |
| `strata-qwen4-35b-a3b-iq3xxs-4streams.linux.json` | Example config: IQ3_XXS GSQ-RCO, 4 streams, 256k context per stream, all documented tuning parameters set. |
| `run-strata.sh` | Launcher script. |

## Quick start

1. Read `STRATA-QWEN4-GUIDE.md`.
2. Edit the config file: replace `__MODELS__` and `__STRATA__` placeholders, set the
   vision engine path and GPU entries.
3. `chmod +x run-strata.sh && ./run-strata.sh`.
4. Verify: `curl http://127.0.0.1:2345/v1/models` returns HTTP 200.

## Notes

- The guide makes no claim that any tuning value is optimal. Every parameter is a knob;
  tune it to your GPU, RAM, and workload.
- The recommended chat template is the
  [Qwen4 Advanced Chat Template](https://huggingface.co/ponzles/Qwen4-35B-A3B-Advanced-Chat-Template).
- Found something stale after a Strata update? Open an issue with your Strata and engine
  versions.

---
by [ponzles](https://github.com/charles-le-ponzi)
