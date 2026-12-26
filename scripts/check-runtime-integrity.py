#!/usr/bin/env python3
"""Исходные контракты PocketForge v30. Не заменяет сборку Xcode."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1] / "TendiesMaker"

def text(relative):
    return (root / relative).read_text(encoding="utf-8-sig")

def count(source, value):
    return source.count(value)

engine = text("Utils/Hotd0gEngine.swift")
assert count(engine, "static func discardRuntimeState()") == 1
assert count(engine, "private static func withAccessLocked<T>(") == 1
assert "withAccess(path:" not in engine
assert re.search(r"let fields = \[[^\n;]*\"errnoValue\"[^\n;]*\]", engine)
assert engine.count("permissionDenied = true") == 3

app = text("App.swift")
assert "NSSetUncaughtExceptionHandler" in app
rootview = text("Views/AppRootView.swift")
assert "GhostArtwork.image" not in rootview
assert "setCompact(compact)" in rootview
assert text("Views/ReferenceHomeView.swift").count(".forgeFeatureLifecycle()") >= 10  # 9 routes + embedded Tweaks/Lara

tweaks = text("Views/TweaksView.swift")
run = tweaks.index("    func apply(inPlaceWrite:")
tail = tweaks[tweaks.index("    func apply(inPlaceWrite:"):tweaks.index("    func revert()")]
assert tail.count("guard let self, self.operationID == runID else { return }") == 2
assert tweaks.count("operationID == runID") == 6

gestalt = text("Utils/MobileGestaltManager.swift")
assert "options: [.withoutOverwriting]" in gestalt
assert "VerificationError(reason:" in gestalt
assert "try? saveManifest(" not in gestalt[:gestalt.index("// MARK: - Revert")]

worse = text("Utils/WorseQueryEngine.swift")
assert worse.count("wq_acquire(") == 2
assert "handle == -5 || handle == -6" in worse
assert "!altFlags" in worse

statusbar = text("Utils/StatusBarManager.swift")
tools = text("Views/DraftToolsView.swift")
assert "hd_statusbar_apply_options" in statusbar
assert "hd_statusbar_read_options" in statusbar
assert "model.apply(settings: draft)" in tools
assert "SystemBackgroundAssertion.begin()" in tools

shim = text("Hotd0g/Hotd0gShim.m")
assert "hd_statusbar_apply_options" in shim
assert "hd_statusbar_read_options" in shim
assert "HDStatusBarSetText" in shim

print("PASS: source contracts for Hotd0g/Tweaks/lifecycle/backup/StatusBar (not native compilation)")
