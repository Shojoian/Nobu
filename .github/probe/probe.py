"""Reads source lists of other extension formats and reports how their packages are built.

For each list it prints, as workflow annotations, the index's shape and, for a few packages, their
files, manifests, WebAssembly imports and exports (Aidoku) or the globals and methods a JavaScript
bundle uses (Paperback). Nothing is installed or run.
"""
import io
import json
import re
import sys
import urllib.request
import zipfile
from collections import Counter

UA = {"User-Agent": "Mozilla/5.0 (KuraProbe)"}


def get(url, limit=40_000_000):
    request = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read(limit)


def leb(data, pos):
    result = shift = 0
    while True:
        byte = data[pos]
        pos += 1
        result |= (byte & 0x7F) << shift
        shift += 7
        if byte < 0x80:
            return result, pos


def name(data, pos):
    length, pos = leb(data, pos)
    return data[pos:pos + length].decode("utf-8", "replace"), pos + length


def wasm_interface(data):
    """The (module, field, kind) imports and the export names of a WebAssembly module."""
    imports, exports = [], []
    if data[:4] != b"\0asm":
        return imports, exports
    pos = 8
    while pos < len(data):
        section = data[pos]
        size, pos = leb(data, pos + 1)
        end = pos + size
        if section == 2:
            count, p = leb(data, pos)
            for _ in range(count):
                module, p = name(data, p)
                field, p = name(data, p)
                kind = data[p]
                p += 1
                if kind == 0:
                    _, p = leb(data, p)
                elif kind == 1:
                    p += 1
                    flags, p = leb(data, p)
                    _, p = leb(data, p)
                    if flags & 1:
                        _, p = leb(data, p)
                elif kind == 2:
                    flags, p = leb(data, p)
                    _, p = leb(data, p)
                    if flags & 1:
                        _, p = leb(data, p)
                elif kind == 3:
                    p += 2
                imports.append(f"{module}.{field}:{'fmtg'[kind] if kind < 4 else kind}")
        elif section == 7:
            count, p = leb(data, pos)
            for _ in range(count):
                field, p = name(data, p)
                kind = data[p]
                _, p = leb(data, p + 1)
                exports.append(f"{field}:{kind}")
        pos = end
    return imports, exports


REPORT = []


def note(title, body):
    REPORT.append(f"## {title}\n\n```\n{body}\n```\n")
    print(f"== {title}\n{body}\n")


def aidoku(address):
    index = json.loads(get(address))
    entries = index.get("sources", index) if isinstance(index, dict) else index
    base = address.rsplit("/", 1)[0] + "/"
    report = [f"index type {type(index).__name__}; top keys {list(index)[:12] if isinstance(index, dict) else '-'}",
              f"{len(entries)} entries; first entry: {json.dumps(entries[0])[:1500]}"]
    imports_seen = Counter()
    exports_seen = Counter()
    for entry in entries[:12]:
        path = entry.get("downloadURL") or entry.get("file") or entry.get("download")
        if not path:
            report.append(f"no package path in {list(entry)}")
            continue
        url = path if path.startswith("http") else base + path.lstrip("/")
        try:
            package = zipfile.ZipFile(io.BytesIO(get(url)))
        except Exception as error:  # noqa: BLE001
            report.append(f"{url}: {error}")
            continue
        names = package.namelist()
        report.append(f"package {path}: {names}")
        for item in names:
            if item.endswith("source.json"):
                report.append(f"source.json: {package.read(item).decode()[:1500]}")
            if item.endswith((".json")) and not item.endswith("source.json"):
                report.append(f"{item}: {package.read(item).decode()[:600]}")
            if item.endswith(".wasm"):
                imports, exports = wasm_interface(package.read(item))
                imports_seen.update(imports)
                exports_seen.update(exports)
    report.append("imports: " + ", ".join(sorted(imports_seen)))
    report.append("exports: " + ", ".join(sorted(exports_seen)))
    note(f"aidoku {address}", "\n".join(report))


JS_CALLS = re.compile(r"\bApp\.(\w+)|\b(create[A-Z]\w+)\(|\bthis\.requestManager\.(\w+)|\b(Application\.\w+)")
METHODS = re.compile(r"\basync\s+(\w+)\s*\(|\b(\w+)\s*\([^()]*\)\s*\{\s*return\s+__awaiter")


def paperback(address):
    base = address if address.endswith("/") else address + "/"
    versioning = json.loads(get(base + "versioning.json"))
    sources = versioning.get("sources", [])
    report = [f"versioning keys {list(versioning)}; builtWith {versioning.get('builtWith')}",
              f"{len(sources)} sources; first: {json.dumps(sources[0])[:1200] if sources else '-'}"]
    calls, methods = Counter(), Counter()
    for source in sources[:3]:
        identifier = source.get("id")
        try:
            bundle = get(f"{base}{identifier}/index.js").decode("utf-8", "replace")
        except Exception as error:  # noqa: BLE001
            report.append(f"{identifier}: {error}")
            continue
        report.append(f"{identifier}/index.js: {len(bundle)} bytes; starts {bundle[:300]!r}; ends {bundle[-400:]!r}")
        for match in JS_CALLS.finditer(bundle):
            calls.update([next(g for g in match.groups() if g)])
        for match in METHODS.finditer(bundle):
            methods.update([next(g for g in match.groups() if g)])
        for word in ("exports.", "var Sources", "Sources =", "globalThis", "module.exports", "require("):
            report.append(f"  {word!r} x{bundle.count(word)}")
    report.append("calls: " + ", ".join(f"{k}x{v}" for k, v in calls.most_common(80)))
    report.append("methods: " + ", ".join(f"{k}x{v}" for k, v in methods.most_common(60)))
    note(f"paperback {address}", "\n".join(report))


def main(path, out):
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        kind, address = line.split(maxsplit=1)
        try:
            (aidoku if kind == "aidoku" else paperback)(address)
        except Exception as error:  # noqa: BLE001
            note(f"{kind} {address} failed", repr(error))
    with open(out, "w", encoding="utf-8") as handle:
        handle.write("# Extension formats probe\n\n" + "\n".join(REPORT))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
