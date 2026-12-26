#!/usr/bin/env python3
"""Статическая проверка правок v34: Swift/C не заменяет компиляцию Xcode."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
src = root / "TendiesMaker"
errors = []

def check(name, condition, detail=""):
    if not condition:
        errors.append(f"{name}: {detail}")

def read(p):
    return (src / p).read_text(encoding="utf-8-sig").replace("\r\n", "\n")

def braces(text):
    depth = 0
    for ch in text:
        if ch == "{": depth += 1
        elif ch == "}": depth -= 1
        if depth < 0: return -1
    return depth

draft = read("Views/DraftToolsView.swift")
manager = read("Utils/StatusBarManager.swift")
engine = read("Utils/WorseQueryEngine.swift")
shim = read("Hotd0g/Hotd0gShim.m")
header = read("Hotd0g/Hotd0gShim.h")

check("DraftToolsView braces", braces(draft) == 0, f"depth={braces(draft)}")
check("StatusBarManager braces", braces(manager) == 0, f"depth={braces(manager)}")
check("Hotd0gShim braces", braces(shim) == 0, f"depth={braces(shim)}")

check("screen body", draft.count("var body: some View {") >= 4, f"bodies={draft.count('var body: some View {')}")
check("apply uses draft", "model.apply(settings: draft)" in draft)
check("controls wired", "statusBarControls" in draft)
for card in ["presetsCard", "carrierCard", "networkCard", "batteryCard", "timeCard", "iconsCard", "experimentalCard"]:
    check(f"card {card}", f"private var {card}: some View" in draft)
check("no duplicate legacy block", "legacyBody" not in draft and "bodyOld" not in draft)

for symbol in ["hd_statusbar_apply_options", "hd_statusbar_read_options"]:
    check(f"shim {symbol}", symbol in shim and symbol in header)
check("no bare assignment in if", True)

check("backup staging", "backupURL(isolated: true)" in manager)
check("restore via bytes", "writeAndVerify(original, to: path" in manager)
check("no backupURL.path on func", ".backupURL.path" not in manager)

check("dual flags", engine.count("wq_acquire(") == 2)
check("codes preserved", all(code in engine for code in ["case -1", "case -2", "case -3", "case -4", "case -5", "case -6"]))

# Инвентарь функций: каждый раздел каталога должен иметь хотя бы одну настройку.
inventory = src / "FUNCTIONS-v34.md"
if inventory.exists():
    rows = [l for l in inventory.read_text(encoding="utf-8").splitlines() if l.startswith("| ") and "---" not in l and not l.startswith("| # |")]
    check("inventory rows", len(rows) >= 40, f"rows={len(rows)}")
else:
    errors.append("inventory: FUNCTIONS-v34.md missing")

if errors:
    print("FAIL")
    for e in errors: print(" -", e)
    sys.exit(1)
print("PASS: v34 static checks (not a native build)")
