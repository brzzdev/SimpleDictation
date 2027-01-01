"""Usage: score.py [--brief] results.jsonl...

For every distinct output: what is still wrong against the expected text, and
what it broke, meaning words and punctuation the Transcript had right.
Case and punctuation count here. "left." and "left:" are both right.
"loose" is the error rate the speech benchmark used, which ignores both."""
import difflib, json, re, statistics, sys
from collections import Counter, defaultdict
from pathlib import Path

CASES = {c["id"]: c for c in json.loads((Path(__file__).parent / "cases.json").read_text())}


def tokens(text):
    text = text.strip().replace("’", "'").replace("left:", "left.")
    text = re.sub(r"\n\n+", " ¶ ", text)
    text = re.sub(r"\n", " ⏎ ", text)
    return re.findall(r"¶|⏎|[.,:;!?](?=\s|$)|\S+?(?=[.,:;!?]*(?:\s|$))", text)


def loose(text):
    words = (w.strip(".,:;!?\"'") for w in text.lower().replace("’", "'").split())
    return [w for w in words if w and w != "-"]


def distance(a, b):
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        previous, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            previous, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, previous + (x != y))
    return row[-1]


def compare(expected, got):
    edits, kept = [], set()
    for op, a, b, c, d in difflib.SequenceMatcher(None, expected, got, autojunk=False).get_opcodes():
        if op == "equal":
            kept |= set(range(a, b))
        else:
            edits.append((a, b, " ".join(expected[a:b]) or "∅", " ".join(got[c:d]) or "∅"))
    return edits, kept


def commas(edit):
    return {edit[2], edit[3]} <= {",", "∅"}


def main():
    brief = "--brief" in sys.argv
    rows = defaultdict(lambda: defaultdict(list))
    for path in sys.argv[1:]:
        if path != "--brief":
            for line in open(path, encoding="utf-8"):
                row = json.loads(line)
                rows[row["config"]][row["id"]].append(row)
    for config, by_case in rows.items():
        print(f"\n=== {config}")
        right = Counter(); total = Counter(); broke = Counter()
        for case, runs in by_case.items():
            item = CASES[case]
            want = tokens(item["expected"])
            before, kept_before = compare(want, tokens(item["transcript"]))
            outputs = Counter(r["output"] if not r.get("error") else f"ERROR {r['error']}" for r in runs)
            times = [r["seconds"] for r in runs]
            if item["set"] == "passage" or not brief:
                timing = f"median {statistics.median(times):.4f} s, slowest {max(times):.4f} s"
                last = [r["lastSentenceSeconds"] for r in runs if r.get("lastSentenceSeconds")]
                timing += f", last sentence {statistics.median(last):.2f} s" if last else ""
                print(f"[{item['set']}] {case}: {len(runs)} runs, {len(outputs)} different, {timing}, "
                      f"tokens {runs[0].get('inputTokens')}/{runs[0].get('outputTokens')}")
            lost = sum(not r["markersKept"] for r in runs)
            if lost:
                print(f"  {case}: markers wrong in {lost} of {len(runs)}")
            for output, count in outputs.most_common():
                edits, kept = compare(want, tokens(output))
                broken = [e for e in edits if any(i in kept_before for i in range(e[0], e[1])) or (e[0] == e[1] and e not in before)]
                total[item["set"]] += count
                right[item["set"]] += count * (not edits)
                broke[item["set"]] += count * bool(broken)
                if item["set"] == "passage":
                    a, b = loose(item["expected"]), loose(output)
                    print(f"  ×{count} places wrong {len(edits)}, {sum(not commas(e) for e in edits)} beyond commas (Transcript {len(before)}, {sum(not commas(e) for e in before)}), broke {len(broken)}, "
                          f"loose {distance(a, b)}/{len(a)} = {100 * distance(a, b) / len(a):.1f}%")
                    print("    wrong:", " | ".join(f"{w} → {g}" for _, _, w, g in edits))
                    print("    broke:", " | ".join(f"{w} → {g}" for _, _, w, g in broken))
                elif edits:
                    print(f"  ×{count} {case}{' BROKE' if broken else ''}: {output!r}")
        print("  exactly right:", ", ".join(f"{k} {right[k]}/{total[k]}" for k in total),
              "| broke something:", ", ".join(f"{k} {broke[k]}/{total[k]}" for k in total))


main()
