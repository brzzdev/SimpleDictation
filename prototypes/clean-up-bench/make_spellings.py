"""Usage: make_spellings.py varcon.txt > spellings.tsv
American to British ("-ise") pairs with one right answer, filtered from VarCon 7e41e52."""
import re, sys
from collections import defaultdict

british, accepted, level = defaultdict(set), set(), 99
for line in open(sys.argv[1], encoding="iso-8859-1"):
    line = line.split("#")[0].rstrip() if not line.startswith("#") else line
    if line.startswith("# "):
        level = int(m.group(1)) if (m := re.search(r"\(level (\d+)\)", line)) else 99
        continue
    if line.startswith("#") or ":" not in line:
        continue
    forms = []
    for part in line.split(" | ")[0].split(" / "):
        tags, _, word = part.partition(": ")
        forms.append((set(tags.split()), word.strip()))
    accepted |= {w for t, w in forms if any(x.startswith("B") for x in t)}
    preferred = {w for t, w in forms if "B" in t}
    for tags, word in forms:
        if "A" in tags and level <= 60:
            british[word] |= preferred or {word}
pairs = {a: next(iter(b)) for a, b in british.items()
         if len(b) == 1 and a not in accepted and a not in b and a.islower() and "'" not in a}
pairs |= {"gray": "grey", "grays": "greys", "aging": "ageing", "sulfur": "sulphur"}
for a in sorted(pairs):
    print(a, pairs[a], sep="\t")
