#!/usr/bin/env python3
"""LGPD gate: what the code does with personal data must match docs/lgpd/inventory.json, or the build fails.

  inventory    every Firestore collection used by the rules or the Cloud Functions is described: data, purpose, legal basis, retention
  sensitive    health data rests on specific consent (art. 11, I)
  erasure      every collection marked as erased with the account is covered by functions/lib/accountDeletion.js (art. 18, VI)
  consent      the app, the server and the inventory agree on the notice's version, and the account can't be created without it
  rights       the app still offers the copy of the data and the account deletion (art. 18, II, V and VI)
  sharing      every host the app or the server contacts is declared, with what it receives (art. 9, V)
  minimising   no analytics, advertising or tracking SDK; nothing personal written to logs (art. 6, III)

A passing check is evidence, not a legal opinion: it can't judge whether a purpose is legitimate or a notice is clear.
With --release the controller's name and contact must be filled in too (art. 9, III and IV; art. 41).

Usage: lgpd_check.py [--root DIR] [--release]      Exit code 1 when anything is found.
"""
import argparse
import json
import pathlib
import re
import sys

REQUIRED = ("data", "purpose", "legalBasis", "retention")
TRACKER = r"(FirebaseAnalytics|GoogleAnalytics|FBSDK\w*|FacebookCore|AppsFlyer\w*|AdjustSdk|Adjust|Mixpanel|Amplitude\w*|Segment|GoogleMobileAds|AppTrackingTransparency|AdSupport)"
TRACKER_IMPORT = re.compile(r"^\s*(@\w+\s+)?import\s+" + TRACKER + r"\b")
TRACKER_LINKED = re.compile(r"product:\s*" + TRACKER + r"\b")
PERSONAL_IN_LOG = re.compile(r"(console\.(log|info|warn|error|debug)|\bprint|\bNSLog|\bos_log|[lL]ogger\.\w+)\s*\([^)\n]*\b(cpf|email|password|fullName|displayName|token|uid|weightKg|heightCm)\b", re.IGNORECASE)
HOST = re.compile(r"https://([a-z0-9.-]+\.[a-z]{2,})", re.IGNORECASE)
NOT_CONTACTED = {"www.w3.org", "www.apple.com"}


def swift(root):
    for base in ("App", "Sources"):
        yield from sorted((root / base).rglob("*.swift"))


def functions(root):
    yield root / "functions" / "index.js"
    yield from sorted((root / "functions" / "lib").glob("*.js"))


def code_lines(path):
    if not path.exists():
        return
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.lstrip().startswith(("//", "*", "/*")):
            yield number, line


def collections_in_code(root):
    found = {}
    rules = root / "firebase" / "firestore.rules"
    text = re.sub(r"//[^\n]*", "", rules.read_text(encoding="utf-8")) if rules.exists() else ""
    for path in re.findall(r"match\s+((?:/[A-Za-z]+/\{\w+\})+)", text):
        for name in re.findall(r"/([A-Za-z]+)/\{", path):
            if name != "databases":
                found.setdefault(name, "firebase/firestore.rules")
    for path in functions(root):
        for _, line in code_lines(path):
            for literal in re.findall(r"(?:doc|collection|collectionGroup)\(\s*[`'\"]([^`'\"]+)", line):
                parts = re.sub(r"\$\{[^}]*\}", "ID", literal).split("/")
                for name in parts[::2]:
                    if re.fullmatch(r"[A-Za-z]+", name):
                        found.setdefault(name, str(path.relative_to(root)))
    return found


def erased_collections(root):
    path = root / "functions" / "lib" / "accountDeletion.js"
    if not path.exists():
        return set()
    text = path.read_text(encoding="utf-8")
    listed = re.search(r"const COVERED = \[(.*?)\];", text, re.DOTALL)
    names = set(re.findall(r"'([A-Za-z]+)'", listed.group(1))) if listed else set()
    names |= set(re.findall(r"collection: '([A-Za-z]+)', field: '\w+' \}", text))
    # Everything under students/{uid} goes with it (recursiveDelete).
    if "students" in names:
        rules = (root / "firebase" / "firestore.rules").read_text(encoding="utf-8")
        block = re.search(r"match /students/\{studentId\} \{(.*?)\n    \}\n", rules, re.DOTALL)
        names |= set(re.findall(r"match /([A-Za-z]+)/\{", block.group(1))) if block else set()
    return names


def check(root, release=False):
    problems = []
    path = root / "docs" / "lgpd" / "inventory.json"
    if not path.exists():
        return ["inventory: docs/lgpd/inventory.json is missing"]
    inventory = json.loads(path.read_text(encoding="utf-8"))
    declared = inventory.get("collections", {})

    used = collections_in_code(root)
    for name, where in sorted(used.items()):
        if name not in declared:
            problems.append(f"inventory: collection `{name}` ({where}) is not described in docs/lgpd/inventory.json")
    for name in sorted(set(declared) - set(used)):
        problems.append(f"inventory: `{name}` is described but no longer used; remove it")
    erased = erased_collections(root)
    for name, entry in sorted(declared.items()):
        for field in REQUIRED:
            if not entry.get(field):
                problems.append(f"inventory: `{name}` has no {field}")
        if entry.get("sensitive") and "art. 11, I" not in entry.get("legalBasis", ""):
            problems.append(f"sensitive: `{name}` holds health data without specific consent as its legal basis")
        if entry.get("erasedWithAccount") and name not in erased:
            problems.append(f"erasure: `{name}` should be erased with the account, but functions/lib/accountDeletion.js doesn't cover it")

    def number(relative, pattern):
        file = root / relative
        match = re.search(pattern, file.read_text(encoding="utf-8")) if file.exists() else None
        return int(match.group(1)) if match else None
    versions = {
        "docs/lgpd/inventory.json": inventory.get("healthConsentVersion"),
        "app": number("Sources/Domain/Entities/Privacy.swift", r"currentVersion = (\d+)"),
        "server": number("functions/lib/registrations.js", r"HEALTH_CONSENT_VERSION = (\d+)"),
    }
    if None in versions.values() or len(set(versions.values())) != 1:
        problems.append(f"consent: the notice's version differs or is missing: {versions}")

    source = {str(p.relative_to(root)): p.read_text(encoding="utf-8") for p in swift(root)}
    everything = "\n".join(source.values())
    for needle, what in (("acceptsHealthData &&", "consent: creating an account no longer requires accepting the health-data notice"),
                         ("PersonalDataExport(", "rights: the app no longer offers a copy of the student's data"),
                         ("AccountDeletionClient(", "rights: the app no longer offers account deletion")):
        if needle not in everything:
            problems.append(what)
    server = root / "functions" / "index.js"
    if server.exists() and "exports.deleteAccount" not in server.read_text(encoding="utf-8"):
        problems.append("rights: the server has no deleteAccount endpoint")

    hosts = inventory.get("hosts", {})
    for file in [*swift(root), *functions(root)]:
        for line_number, line in code_lines(file):
            where = f"{file.relative_to(root)}:{line_number}"
            for host in HOST.findall(line):
                if host.lower() not in hosts and host.lower() not in NOT_CONTACTED and not host.endswith(".invalid"):
                    problems.append(f"sharing: {where} contacts `{host}`, which is not declared in the inventory")
            if TRACKER_IMPORT.search(line):
                problems.append(f"minimising: {where} uses an analytics, advertising or tracking SDK")
            if PERSONAL_IN_LOG.search(line):
                problems.append(f"minimising: {where} may write personal data to a log")
    project = root / "project.yml"
    if project.exists() and TRACKER_LINKED.search(project.read_text(encoding="utf-8")):
        problems.append("minimising: project.yml links an analytics, advertising or tracking SDK")

    if release:
        for field in ("name", "contact"):
            value = inventory.get("controller", {}).get(field, "")
            if not value or value.startswith("A definir"):
                problems.append(f"release: controller.{field} must be filled in docs/lgpd/inventory.json")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(pathlib.Path(__file__).resolve().parents[2]))
    parser.add_argument("--release", action="store_true")
    options = parser.parse_args()
    problems = check(pathlib.Path(options.root).resolve(), options.release)
    for problem in problems:
        print(f"✗ {problem}")
    print(f"LGPD: {len(problems)} problem(s).")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
