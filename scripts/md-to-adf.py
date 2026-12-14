#!/usr/bin/env python3
"""Convert a subset of Markdown to Atlassian Document Format (ADF) JSON.

acli's `--description-file` accepts ADF JSON but does NOT render Markdown
(plain text is stored verbatim). This converts first, so ticket bodies can
be authored in Markdown and stored as rich Jira content.

Usage:
    python3 md-to-adf.py input.md          # ADF JSON to stdout
    python3 md-to-adf.py < input.md        # read from stdin
    cat input.md | python3 md-to-adf.py -

Then:
    acli jira workitem edit --key KEY-1 --description-file out.json --yes

Supported: headings (#..######), paragraphs, bold, italics, inline code,
strikethrough, links, bullet/ordered lists (nested via 2-space indent),
blockquotes, fenced code blocks, tables (header + rows), horizontal rules.
Anything unrecognised degrades to plain text.
"""
import json
import re
import sys

ADF_DOC = {"type": "doc", "version": 1}

_TOKEN = re.compile(
    r"(?P<code>`[^`]+`)"
    r"|(?P<bold>\*\*[^*]+\*\*)"
    r"|(?P<strike>~~[^~]+~~)"
    r"|(?P<link>\[[^\]]+\]\([^)]+\))"
    r"|(?P<italic>(?<![\w*])\*[^*\n]+\*(?![\w*]))"
)


def inline(text):
    nodes = []
    pos = 0
    for m in _TOKEN.finditer(text):
        if m.start() > pos:
            nodes.append(_text(text[pos:m.start()]))
        kind = m.lastgroup
        raw = m.group()
        if kind == "code":
            nodes.append(_text(raw[1:-1], [{"type": "code"}]))
        elif kind == "bold":
            nodes.append(_text(raw[2:-2], [{"type": "strong"}]))
        elif kind == "strike":
            nodes.append(_text(raw[2:-2], [{"type": "strike"}]))
        elif kind == "italic":
            nodes.append(_text(raw[1:-1], [{"type": "em"}]))
        elif kind == "link":
            lm = re.match(r"\[([^\]]+)\]\(([^)]+)\)", raw)
            nodes.append(_text(lm.group(1), [{"type": "link", "attrs": {"href": lm.group(2)}}]))
        pos = m.end()
    if pos < len(text):
        nodes.append(_text(text[pos:]))
    return [n for n in nodes if n["text"]] or [_text("")]


def _text(value, marks=None):
    node = {"type": "text", "text": value}
    if marks:
        node["marks"] = marks
    return node


def _para(text):
    return {"type": "paragraph", "content": inline(text)}


def _heading(level, text):
    return {"type": "heading", "attrs": {"level": level}, "content": inline(text)}


def _table_row(cells, header):
    cell_type = "tableHeader" if header else "tableCell"
    return {
        "type": "tableRow",
        "content": [
            {"type": cell_type, "attrs": {}, "content": [_para(c.strip())]}
            for c in cells
        ],
    }


def _split_row(line):
    line = line.strip().strip("|")
    return [c.strip() for c in line.split("|")]


def convert(md):
    lines = md.replace("\r\n", "\n").split("\n")
    blocks = []
    i = 0
    n = len(lines)

    def flush_para(buf):
        if buf:
            blocks.append(_para(" ".join(buf)))
            buf.clear()

    para = []
    while i < n:
        line = lines[i]
        stripped = line.strip()

        if stripped.startswith("```"):
            flush_para(para)
            lang = stripped[3:].strip()
            i += 1
            code = []
            while i < n and not lines[i].strip().startswith("```"):
                code.append(lines[i])
                i += 1
            i += 1
            attrs = {"language": lang} if lang else {}
            blocks.append({
                "type": "codeBlock",
                "attrs": attrs,
                "content": [_text("\n".join(code))] if code else [],
            })
            continue

        if not stripped:
            flush_para(para)
            i += 1
            continue

        if re.fullmatch(r"-{3,}|\*{3,}|_{3,}", stripped):
            flush_para(para)
            blocks.append({"type": "rule"})
            i += 1
            continue

        hm = re.match(r"(#{1,6})\s+(.*)", stripped)
        if hm:
            flush_para(para)
            blocks.append(_heading(len(hm.group(1)), hm.group(2)))
            i += 1
            continue

        if stripped.startswith("|") and i + 1 < n and re.fullmatch(
            r"\|?[\s:|-]+\|?", lines[i + 1].strip()
        ) and "-" in lines[i + 1]:
            flush_para(para)
            header = _split_row(stripped)
            rows = [_table_row(header, True)]
            i += 2
            while i < n and lines[i].strip().startswith("|"):
                rows.append(_table_row(_split_row(lines[i]), False))
                i += 1
            blocks.append({"type": "table", "attrs": {"isNumberColumnEnabled": False, "layout": "default"}, "content": rows})
            continue

        if stripped.startswith(">"):
            flush_para(para)
            quote = []
            while i < n and lines[i].strip().startswith(">"):
                quote.append(re.sub(r"^\s*>\s?", "", lines[i]))
                i += 1
            blocks.append({"type": "blockquote", "content": [_para(" ".join(quote))]})
            continue

        if re.match(r"\s*([*+-]|\d+\.)\s+", line):
            flush_para(para)
            block, i = _parse_list(lines, i, n)
            blocks.append(block)
            continue

        para.append(stripped)
        i += 1

    flush_para(para)
    if not blocks:
        blocks = [_para("")]
    return {**ADF_DOC, "content": blocks}


def _indent(line):
    return len(line) - len(line.lstrip(" "))


def _parse_list(lines, i, n, base_indent=None):
    first = lines[i]
    base_indent = _indent(first) if base_indent is None else base_indent
    ordered = bool(re.match(r"\s*\d+\.\s+", first))
    list_type = "orderedList" if ordered else "bulletList"
    items = []
    while i < n:
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        ind = _indent(line)
        m = re.match(r"\s*([*+-]|\d+\.)\s+(.*)", line)
        if not m or ind < base_indent:
            break
        if ind > base_indent:
            child, i = _parse_list(lines, i, n, ind)
            if items:
                items[-1]["content"].append(child)
            continue
        items.append({"type": "listItem", "content": [_para(m.group(2))]})
        i += 1
    return {"type": list_type, "content": items}, i


def main():
    args = [a for a in sys.argv[1:] if a != "-"]
    if args:
        with open(args[0], encoding="utf-8") as fh:
            md = fh.read()
    else:
        md = sys.stdin.read()
    json.dump(convert(md), sys.stdout, ensure_ascii=False)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
