#!/usr/bin/env python3
"""Local sanity checks for the LCEdgeDock project.

Run independently of Xcode before building.
This catches missing files and obvious inconsistencies before push.
"""
import pathlib
import re
import sys
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
errors = []

required = [
    "project.yml",
    "README.md",
    "Vendor/ImmortalizerJailed/LICENSE",
    "Vendor/ImmortalizerJailed/NOTICE.md",
    "Vendor/ImmortalizerJailed/main.m",
    "Vendor/ImmortalizerJailed/tools/compile-translations.py",
    "docs/DESIGN.md",
    "LCAdvancedBackgroundDylib/Bootstrap.m",
    "LCAdvancedBackgroundDylib/GuestBridge.h",
    "LCAdvancedBackgroundDylib/InlineDiagnostics.swift",
    "LCAdvancedBackgroundDylib/GlobalUpdateControls.swift",
    "LCAdvancedBackgroundDylib/PluginRelease.swift",
    "LCAdvancedBackgroundDylib/PluginUpdater.swift",
    "LCAdvancedBackgroundDylib/KeepAliveControls.swift",
    "LCAdvancedBackgroundDylib/KeepAlivePreference.swift",
    "Vendor/ImmortalizerJailed/State/IMState.m",
    "Vendor/ImmortalizerJailed/UI/IMControlSheetViewController.m",
    "Vendor/ImmortalizerJailed/Support/IMUpdateChecker.m",
    "LCAdvancedBackgroundDylib/AdvancedBackground.swift",
    "LCAdvancedBackgroundDylib/CardSwitcher.swift",
    "LCAdvancedBackgroundDylib/FloatingOrb.swift",
    "LCAdvancedBackgroundDylib/Thumbnails.swift",
    ".github/workflows/build-dylib.yml",
]
for rel in required:
    if not (ROOT / rel).is_file():
        errors.append(f"missing file: {rel}")

project = (ROOT / "project.yml").read_text(encoding="utf-8")
for needle in ["LCAdvancedBackgroundDylib", "library.dynamic",
               "Vendor/ImmortalizerJailed/tools/compile-translations.py",
               "IMTranslations.inc",
               "LCAB_VERSION=$(MARKETING_VERSION)",
               "PRODUCT_NAME: LCAdvancedBackground",
               "PRODUCT_MODULE_NAME: LCAdvancedBackgroundDylib"]:
    if needle not in project:
        errors.append(f"project.yml missing: {needle}")

swift = (ROOT / "LCAdvancedBackgroundDylib/AdvancedBackground.swift").read_text(encoding="utf-8")
# Symbols verified to exist (source browser build history): the
# guessed UIScene.didConnectNotification must never come back.
if "didConnectNotification" in swift:
    errors.append("AdvancedBackground.swift uses nonexistent UIScene.didConnectNotification")
for needle in ["LCEdgeDockStart", "LP_HOME_PATH", "LC_HOME_PATH"]:
    if needle not in swift:
        errors.append(f"AdvancedBackground.swift missing: {needle}")

vendor = ROOT / "Vendor/ImmortalizerJailed"
entry = vendor / "main.m"
if entry.is_file():
    source = entry.read_text(encoding="utf-8")
    if "IMOrbWindow" in source or (vendor / "UI/IMOrbWindow.m").exists():
        errors.append("Standalone keep-alive orb must remain removed")
    if "constructor" in source or "void LCStartImmortalizer(void)" not in source:
        errors.append("Immortalizer must start explicitly in a guest")
    if 'env["LP_HOME_PATH"]' not in swift or 'LCStartImmortalizer()' not in swift:
        errors.append("Missing LiveProcess guest startup")
compiler = vendor / "tools/compile-translations.py"
if compiler.is_file() and subprocess.run([sys.executable, str(compiler)]).returncode:
    errors.append("Immortalizer translation validation failed")

# Brace balance per Swift file (strings/comments stripped naively):
# an extra closing brace once slipped through to CI undetected.
for rel in ["LCAdvancedBackgroundDylib/AdvancedBackground.swift",
            "LCAdvancedBackgroundDylib/CardSwitcher.swift",
    "LCAdvancedBackgroundDylib/FloatingOrb.swift",
            "LCAdvancedBackgroundDylib/Thumbnails.swift"]:
    text = (ROOT / rel).read_text(encoding="utf-8")
    text = re.sub(r'"(?:\\.|[^"\\])*"', '""', text)
    text = re.sub(r"//[^\n]*", "", text)
    if text.count("{") != text.count("}"):
        errors.append(
            f"{rel} brace imbalance: "
            f"{text.count('{')} open vs {text.count('}')} close")

bootstrap = (ROOT / "LCAdvancedBackgroundDylib/Bootstrap.m").read_text(encoding="utf-8")
if "LCEdgeDockStart" not in bootstrap:
    errors.append("Bootstrap.m does not call LCEdgeDockStart")

workflow = (ROOT / ".github/workflows/build-dylib.yml").read_text(encoding="utf-8")
if "runs-on: macos-26" not in workflow:
    errors.append("workflow runner label is not macos-26")
if "paths: [project.yml]" not in workflow:
    errors.append("workflow is not filtered on project.yml")

version = re.search(r'MARKETING_VERSION:\s*"?([\d.]+)"?', project)
print(f"MARKETING_VERSION: {version.group(1) if version else '?'}")

if errors:
    for error in errors:
        print(f"ERROR: {error}")
    sys.exit(1)
print("validate: OK (source checks only)")
