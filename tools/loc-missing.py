#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Prints the CLDL(@"…") strings of the given source files that src/Core/loc.tsv does not have yet (one per line).
# Usage (from the project root): python3 -I tools/loc-missing.py src/Features/X/Y.m src/UI/Z.m
import io, os, re, sys
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
have = {l.rstrip("\n").split("\t")[0] for l in io.open(os.path.join(root, "src/Core/loc.tsv"), encoding="utf-8") if not l.startswith("#")}
pat, seen = re.compile(r'CLDL\(@"((?:[^"\\]|\\.)*)"\)'), []
for f in sys.argv[1:]:
    for m in pat.finditer(io.open(f, encoding="utf-8").read()):
        k = m.group(1).replace('\\"', '"')
        if k not in have and k not in seen and not k.startswith("#"): seen.append(k)
print("\n".join(seen))
