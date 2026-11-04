#!/usr/bin/env python3
"""Create disposable notes for a Debug app built with a .testing bundle ID."""

import argparse
import json
from pathlib import Path
import tempfile
import uuid


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--directory", type=Path,
                    default=Path(tempfile.gettempdir()) / "MarkyMcMarkface-Testing")
directory = parser.parse_args().directory
if directory.exists() and any(directory.iterdir()):
    parser.error(f"Refusing to overwrite an existing library: {directory}")
directory.mkdir(parents=True, exist_ok=True)

titles = ["00 Inbox", "Alpha Ideas", "Long Reference", "Project 2", "Project 10", "Zulu Archive"]
titles += [f"Note {number:02d}" for number in range(1, 18)]
documents = []
for index, title in enumerate(titles):
    content = f"# {title}\n\nSample note for testing.\n\n- [ ] Capture an idea\n- [x] Keep notes organized\n"
    if title == "Long Reference":
        lines = [f"# {title}", ""]
        while len(lines) < 1191:
            number = len(lines) + 1
            lines.append(f"## Section {number}" if number % 20 == 0
                         else f"Line {number}: a reference with **bold**, *italic*, and `code`.")
        content = "\n".join(lines)
    file_name = f"{title}.md"
    (directory / file_name).write_text(content, encoding="utf-8")
    documents.append({
        "id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"marky-test:{title}")),
        "title": title,
        "createdAt": 800000000 + index,
        "modifiedAt": 800000000 + index,
        "fileName": file_name,
    })

(directory / ".metadata.json").write_text(
    json.dumps({"documents": documents, "folders": []}, indent=2), encoding="utf-8")
print(f"Created {len(documents)} sample notes (largest: 1,191 lines) in {directory}")
