# Clean-Up bench

Throwaway code for [Benchmark Clean-Up](https://github.com/brzzdev/SimpleDictation/issues/10). Never merge it.

CleanUpBench runs the Parakeet Transcript from the [speech bench](https://github.com/brzzdev/SimpleDictation/tree/9a7700dad20501834357d313fc055aa41697c6e1/prototypes/speech-bench), and 32 invented sentences, through rules, Apple's on-device model, and two OpenAI models. `cases.json` holds every input and its expected text. The prompt was tuned on the passage and the `tuning` sentences only, never on the `held-out` ones.

- `prompt.txt` is the final prompt, the same as `prompts/g.txt`. The rest of `prompts/` are earlier tries.
- `results/` holds every output and timing. `results/scores.txt` is the scorer's report.
- `codex-*` results came through the Codex CLI on a ChatGPT subscription. They show quality only: Codex adds about 5,000 tokens of its own, and its timing isn't the API's.
- `results/codex-running/` holds the delays from `app_server.py`, with one Codex process kept running and one request at a time.
- `results/tuning/` holds Apple's output for each earlier prompt, one run each. The Mac was busy, so ignore their times.
- `sandbox-probe/` shows that a sandboxed program can't see or start an installed Codex. Build it with `swiftc`, embed `Info.plist`, and sign it with and without `probe.entitlements`.
- `openai` mode calls the API directly. It was never run to completion, because the account had no credit.

```sh
swift build -c release
bench=.build/release/CleanUpBench
$bench rules --runs 20
$bench apple --limit 15 --set passage --runs 20 [--by-sentence] [--no-rules]
$bench openai --key-file <file> --model gpt-6-luna --tier default --runs 20
$bench codex --home <Codex home> --model gpt-6.1-terra --runs 3
python3 score.py --brief results.jsonl
python3 app_server.py <Codex home> gpt-6.1-terra 8
```

The Codex home needs its own `config.toml` that points `model_instructions_file` at the prompt, with no `AGENTS.md`, or personal instructions reach the model. Put an empty folder named `empty` and the reply's `schema.json` beside it.
