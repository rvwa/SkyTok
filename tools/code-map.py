#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Writes docs/CODE-MAP.md: every source file of the mod with the first line of its own description comment, so a session
# finds the right file without reading the tree. Run: python3 -I tools/code-map.py
import os, re, io
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
out = ["# Карта кода мода (генерируется: `python3 -I tools/code-map.py`)", "",
       "Файл → первая строка его описания. Сборка — `src/Makefile`, строки — `src/Core/loc.tsv`.", ""]
for d, dirs, files in sorted(os.walk(SRC)):
    dirs[:] = sorted(x for x in dirs if not x.startswith("."))
    rel = os.path.relpath(d, SRC)
    items = []
    for f in sorted(files):
        if not f.endswith((".m", ".x", ".xm", ".h", ".c")) or f.endswith(".h") and os.path.exists(os.path.join(d, f[:-2] + ".m")):
            continue
        p = os.path.join(d, f)
        desc, n = "", sum(1 for _ in io.open(p, encoding="utf-8", errors="replace"))
        for line in io.open(p, encoding="utf-8", errors="replace"):
            s = line.strip()
            if not s.startswith("//"): 
                if s and not s.startswith("#"): break
                continue
            s = s.lstrip("/ ").strip()
            if not s or "GNU GPL" in s or s.startswith("SkyTok —"): continue
            desc = re.sub(r"\s+", " ", s)[:150]; break
        items.append(f"- `{f}` ({n}) — {desc}")
    if items:
        out += [f"## {rel}", ""] + items + [""]
io.open(os.path.join(ROOT, "docs", "CODE-MAP.md"), "w", encoding="utf-8").write("\n".join(out))
print("docs/CODE-MAP.md:", sum(1 for x in out if x.startswith("- ")), "files")
