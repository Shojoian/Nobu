"""Prints the crashed thread of each of the app's latest crash reports on this Mac."""
import json
import pathlib

folders = [pathlib.Path.home() / "Library/Logs/DiagnosticReports"]
reports = sorted(
    (path for folder in folders for path in folder.rglob("Nobuyomi*.ips")),
    key=lambda path: path.stat().st_mtime,
)
for path in reports[-3:]:
    try:
        _, _, body = path.read_text(errors="replace").partition("\n")
        report = json.loads(body)
    except (OSError, ValueError) as error:
        print(f"CRASH {path.name}: unreadable ({error})")
        continue
    images = report.get("usedImages", [])
    print(f"CRASH {path.name}")
    print("  exception", json.dumps(report.get("exception"))[:300])
    print("  termination", json.dumps(report.get("termination"))[:400])
    print("  asi", json.dumps(report.get("asi"))[:800])
    for index, thread in enumerate(report.get("threads", [])):
        if not thread.get("triggered"):
            continue
        print(f"  thread {index} {thread.get('name', '')} {thread.get('queue', '')}")
        for frame in thread.get("frames", [])[:28]:
            number = frame.get("imageIndex", -1)
            image = images[number].get("name", "?") if 0 <= number < len(images) else "?"
            symbol = frame.get("symbol", hex(frame.get("imageOffset", 0)))
            print(f"    {image}  {symbol}  {frame.get('sourceFile', '')}:{frame.get('sourceLine', '')}")
if not reports:
    print("No crash reports of the app.")
