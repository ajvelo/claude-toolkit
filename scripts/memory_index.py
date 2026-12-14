import pathlib
import re
import sys

SYNCED_HEADING = "## Synced (unsorted — file these under a section)"


def finalize(memory_dir: pathlib.Path) -> tuple[int, int]:
    removed = 0
    archive = memory_dir / "archive"
    if archive.is_dir():
        for archived in archive.glob("*.md"):
            top = memory_dir / archived.name
            if top.exists():
                top.unlink()
                removed += 1

    index = memory_dir / "MEMORY.md"
    text = index.read_text() if index.exists() else ""
    linked = set(re.findall(r"\(([^)\s]+\.md)\)", text)) | set(re.findall(r"`([^`\s]+\.md)`", text))

    lines = []
    for memory in sorted(memory_dir.glob("*.md")):
        if memory.name == "MEMORY.md" or memory.name in linked:
            continue
        match = re.search(r'^description:\s*"?(.*?)"?\s*$', memory.read_text(), re.M)
        description = match.group(1).replace('\\"', '"') if match else ""
        if len(description) > 120:
            description = description[:117] + "..."
        lines.append(f"- [{memory.stem}]({memory.name}) — {description}")

    if lines:
        if SYNCED_HEADING not in text:
            text = (text.rstrip("\n") + "\n\n" if text.strip() else "") + f"{SYNCED_HEADING}\n"
        index.write_text(text.rstrip("\n") + "\n" + "\n".join(lines) + "\n")
    return removed, len(lines)


if __name__ == "__main__":
    target = pathlib.Path(sys.argv[1]).expanduser()
    removed, indexed = finalize(target)
    print(f"{target}: removed {removed} archived, indexed {indexed} new")
