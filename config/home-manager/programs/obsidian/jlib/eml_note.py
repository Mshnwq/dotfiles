# jlib/eml_note.py
"""
.eml → Obsidian note.

Mail is not text. It is nested MIME parts, RFC 2047 headers, base64 bodies,
Word-generated table soup and `cid:` images that only resolve inside the
message. This turns one `.eml` into one markdown note whose frontmatter is
queryable from a Bases view, with attachments written beside it and inline
images rewritten to wikilinks.

Stdlib only — the vault venv has no bs4, no markdownify, no html2text.
"""

import email
import email.policy
import email.utils
import os
import re
from dataclasses import dataclass, field
from datetime import datetime
from email.header import decode_header, make_header
from html.parser import HTMLParser
from typing import Any, Optional

from obsidian_vault import in_vault, vault_root

# Relative to the vault the note is in (see obsidian_vault).
MAIL_DIR = "_attachments/Mail"  # where the .eml files and their assets live
NOTES_DIR = "1_Notes/Mail"  # where the notes are written


# ── html → markdown ────────────────────────────────────────────────────


@dataclass
class _Node:
    tag: str
    attrs: dict
    kids: list = field(default_factory=list)
    text: str = ""


# Dropped whole. `o:p` and the `v:`/`w:`/`m:` namespaces are Word's own;
# they carry no content and confuse the block/inline split.
_DROP = {"script", "style", "head", "title", "meta", "link", "o:p"}
# The full HTML void set, and it has to be the full one: a void tag sends no
# closing tag, so counting one into the skip depth strands the counter above
# zero and silently swallows the rest of the document.
_VOID = {
    "area", "base", "br", "col", "embed", "hr", "img", "input",
    "link", "meta", "param", "source", "track", "wbr",
}
_BLOCK = {
    "p", "div", "table", "tr", "ul", "ol", "li", "pre", "blockquote",
    "h1", "h2", "h3", "h4", "h5", "h6", "hr", "br", "tbody", "thead",
    # The containers matter as much as the content. Without them `<html>` and
    # `<body>` take the inline path and carry every heading, table and list
    # under them along with it, flattened. Word-authored mail hides the bug by
    # wrapping everything in a <div>; hand-written HTML does not.
    "html", "body", "center", "section", "article", "main", "header",
    "footer", "figure", "figcaption", "dl", "dt", "dd", "form", "fieldset",
}


class _Tree(HTMLParser):
    """HTML → a shallow tree. Comments are dropped, which also disposes of
    the `<!--[if mso]>` conditional blocks Outlook wraps its fallbacks in."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = _Node("root", {})
        self._stack = [self.root]
        self._skip = 0
        self._pre = 0

    def handle_starttag(self, tag, attrs):
        if self._skip or tag in _DROP or ":" in tag:
            if tag not in _VOID:
                self._skip += 1
            return
        node = _Node(tag, dict(attrs))
        self._stack[-1].kids.append(node)
        if tag not in _VOID:
            self._stack.append(node)
        if tag == "pre":
            self._pre += 1

    def handle_endtag(self, tag):
        if self._skip:
            self._skip -= 1
            return
        if tag == "pre" and self._pre:
            self._pre -= 1
        if tag in _VOID:
            return
        for i in range(len(self._stack) - 1, 0, -1):
            if self._stack[i].tag == tag:
                del self._stack[i:]
                return

    def handle_data(self, data):
        if self._skip or not data.strip():
            # Whitespace between block tags is layout, not content. Between
            # inline tags it is a real word gap, so keep a single space.
            if not self._skip and data and self._stack[-1].tag not in _BLOCK:
                self._stack[-1].kids.append(_Node("#text", {}, text=" "))
            return
        if not self._pre:
            # HTML makes no distinction between a newline and a space, so the
            # source's own wrapping must not survive into the markdown — the
            # only newlines that mean anything come from <br> and block ends.
            data = re.sub(r"\s+", " ", data)
        self._stack[-1].kids.append(_Node("#text", {}, text=data))


class HtmlToMarkdown:
    """
    Renders the tree. Two rules carry most of the weight:

    * **`cid:` rewriting.** An inline image is `<img src="cid:image001@…">`,
      which resolves only inside the message. Given the map built while
      extracting attachments, it becomes an embed of the file on disk.
    * **Table triage.** Outlook builds layout with tables, so rendering every
      `<table>` as a pipe table produces garbage. A table with a `<th>` row or
      three-plus columns is real data and becomes GFM; a two-column one is a
      key/value block; a one-column one is just its cells.
    """

    def __init__(self, cid_map: Optional[dict] = None):
        self.cid = cid_map or {}

    def convert(self, source: str) -> str:
        parser = _Tree()
        parser.feed(source)
        parser.close()
        out = self._blocks(parser.root)
        # Word splits one bold phrase across several <b> runs, one per style
        # change, so `<b>视频会议</b><b>Video Meeting</b>` renders as the
        # literal `****`. Stitch neighbouring runs back into one.
        out = re.sub(r"\*\*[ \t]*\*\*", " ", out)
        out = re.sub(r"[ \t]+\n", "\n", out)
        out = re.sub(r"\n{3,}", "\n\n", out)
        return out.strip()

    # ── blocks ─────────────────────────────────────────────────────────
    def _blocks(self, node: _Node, depth: int = 0) -> str:
        chunks: list[str] = []
        inline: list[str] = []

        def flush():
            if inline:
                text = self._tidy("".join(inline))
                if text:
                    chunks.append(text)
                inline.clear()

        for kid in node.kids:
            if kid.tag in _BLOCK or kid.tag in ("table", "li"):
                flush()
                rendered = self._block(kid, depth)
                if rendered:
                    chunks.append(rendered)
            else:
                inline.append(self._inline(kid))
        flush()
        return "\n\n".join(c for c in chunks if c)

    def _block(self, node: _Node, depth: int) -> str:
        tag = node.tag
        if tag == "hr":
            return "---"
        if tag == "br":
            return ""
        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            text = self._tidy(self._inline_kids(node))
            # Mail headings start at h2: h1 is the note title.
            level = min(int(tag[1]) + 1, 6)
            return f"{'#' * level} {text}" if text else ""
        if tag == "table":
            return self._table(node, depth)
        if tag in ("ul", "ol"):
            return self._list(node, tag, depth)
        if tag == "blockquote":
            body = self._blocks(node, depth)
            return "\n".join(f"> {ln}" if ln else ">" for ln in body.splitlines())
        if tag == "pre":
            body = self._raw_text(node).strip("\n")
            return f"```\n{body}\n```" if body else ""
        if tag == "li":
            return self._blocks(node, depth)
        return self._blocks(node, depth)  # p, div, tbody, thead, tr

    def _list(self, node: _Node, tag: str, depth: int) -> str:
        lines, n = [], 0
        for kid in node.kids:
            if kid.tag != "li":
                continue
            n += 1
            marker = f"{n}." if tag == "ol" else "-"
            # Indentation is entirely the parent's job — the continuation
            # padding below already shifts a nested list under its item, so a
            # nested list that also indented itself would land twice over.
            body = self._blocks(kid, depth).strip()
            if not body:
                continue
            # A sub-list wants to sit directly under its parent item, not
            # after a blank line that would make the whole list loose.
            body = re.sub(r"\n\n(?=\s*(?:[-*+]|\d+\.)\s)", "\n", body)
            pad = " " * (len(marker) + 1)
            first, *rest = body.splitlines()
            lines.append(f"{marker} {first}")
            lines.extend(f"{pad}{ln}" if ln else "" for ln in rest)
        return "\n".join(lines)

    # ── tables ─────────────────────────────────────────────────────────
    def _rows(self, node: _Node) -> list[list[_Node]]:
        rows: list[list[_Node]] = []

        def walk(n: _Node, inside: bool):
            for kid in n.kids:
                if kid.tag == "table" and inside:
                    continue  # a nested table belongs to its own cell
                if kid.tag == "tr":
                    rows.append([c for c in kid.kids if c.tag in ("td", "th")])
                    continue
                walk(kid, inside or kid.tag == "tr")

        walk(node, False)
        return rows

    def _table(self, node: _Node, depth: int) -> str:
        rows = self._rows(node)
        rows = [r for r in rows if r]
        if not rows:
            return ""
        width = max(len(r) for r in rows)
        has_header = any(c.tag == "th" for c in rows[0])

        if width >= 3 or has_header:
            return self._pipe_table(rows, width, has_header)
        if width == 2:
            return self._pairs(rows, depth)
        return "\n\n".join(
            b for b in (self._blocks(r[0], depth) for r in rows) if b.strip()
        )

    def _pipe_table(self, rows, width: int, has_header: bool) -> str:
        def cell(node: Optional[_Node]) -> str:
            if node is None:
                return ""
            # A pipe-table cell cannot hold blocks, so flatten and escape.
            text = self._tidy(self._blocks(node, 0).replace("\n", " "))
            return text.replace("|", "\\|").strip()

        grid = [[cell(r[i] if i < len(r) else None) for i in range(width)] for r in rows]
        grid = [r for r in grid if any(c for c in r)]
        if not grid:
            return ""
        head = grid[0] if has_header else [f"Col {i + 1}" for i in range(width)]
        body = grid[1:] if has_header else grid
        out = [
            "| " + " | ".join(head) + " |",
            "| " + " | ".join("---" for _ in range(width)) + " |",
        ]
        out += ["| " + " | ".join(r) + " |" for r in body]
        return "\n".join(out)

    def _pairs(self, rows, depth: int) -> str:
        """Two-column layout table → `**key**` + value. Keeps the value's
        block content, which a pipe table would have to flatten away."""
        out = []
        for row in rows:
            # Rendered inline, then stripped of emphasis: the key is about to
            # be bolded whole, so any `**` inside it would nest into `****` —
            # but it is rendered rather than taken as raw text, because a key
            # cell is often the join link and raw text would drop the href.
            key = self._tidy(self._blocks(row[0], depth).replace("\n", " "))
            # A space, not nothing: the `**` being removed is often the only
            # thing separating two runs, as in `<b>会议主题</b><b>Subject</b>`.
            key = re.sub(r"\s{2,}", " ", re.sub(r"\*+", " ", key)).strip(": ")
            val = self._blocks(row[1], depth).strip() if len(row) > 1 else ""
            if not key and not val:
                continue
            if not key:
                out.append(val)
            elif "\n" in val:
                out.append(f"**{key}**\n\n{val}")
            else:
                out.append(f"**{key}** — {val}" if val else f"**{key}**")
        return "\n\n".join(out)

    # ── inline ─────────────────────────────────────────────────────────
    def _inline_kids(self, node: _Node) -> str:
        return "".join(self._inline(k) for k in node.kids)

    def _inline(self, node: _Node) -> str:
        tag = node.tag
        if tag == "#text":
            return node.text
        if tag == "br":
            return "\n"
        if tag == "img":
            return self._image(node)
        if tag == "a":
            return self._link(node)
        if tag in ("b", "strong"):
            inner = self._inline_kids(node).strip()
            return f"**{inner}**" if inner else ""
        if tag in ("i", "em"):
            inner = self._inline_kids(node).strip()
            return f"*{inner}*" if inner else ""
        if tag == "code":
            inner = self._inline_kids(node).strip()
            return f"`{inner}`" if inner else ""
        if tag in _BLOCK or tag in ("table", "li"):
            # A block that reached here — a bare `<div>` inside a `<span>`,
            # say — is still rendered as one, not merely descended into, or a
            # table nested in an inline wrapper comes out as running text.
            return "\n\n" + self._block(node, 0) + "\n\n"
        return self._inline_kids(node)

    def _image(self, node: _Node) -> str:
        src = (node.attrs.get("src") or "").strip()
        alt = (node.attrs.get("alt") or "").strip()
        if src.startswith("cid:"):
            target = self.cid.get(src[4:].strip("<>"))
            return f"![[{target}]]" if target else ""
        if src.startswith("data:"):
            return ""  # a base64 blob is noise in a note
        if not src:
            return ""
        return f"![{alt}]({src})"

    def _link(self, node: _Node) -> str:
        href = (node.attrs.get("href") or "").strip()
        label = self._tidy(self._inline_kids(node))
        if not href or href.startswith(("#", "javascript:")):
            return label
        if href.startswith("mailto:"):
            return label or href[7:]
        if not label:
            return f"<{href}>"
        if label == href:
            return f"<{href}>"
        return f"[{label}]({href})"

    def _raw_text(self, node: _Node) -> str:
        if node.tag == "#text":
            return node.text
        if node.tag == "br":
            return "\n"
        return "".join(self._raw_text(k) for k in node.kids)

    @staticmethod
    def _tidy(text: str) -> str:
        text = text.replace("\u00a0", " ").replace("\u200b", "")
        text = re.sub(r"[ \t]{2,}", " ", text)
        text = re.sub(r" *\n *", "\n", text)
        return text.strip()


# ── icalendar ──────────────────────────────────────────────────────────


def parse_ics(source: str) -> dict:
    """
    The VEVENT fields worth keeping. Deliberately not a full iCalendar
    implementation — RRULE, VALARM and VTIMEZONE are skipped.
    """
    source = re.sub(r"\r?\n[ \t]", "", source)  # unfold continuation lines
    event: dict[str, Any] = {"attendees": []}
    depth_vevent = False

    for line in source.splitlines():
        if line.startswith("BEGIN:VEVENT"):
            depth_vevent = True
            continue
        if line.startswith("END:VEVENT"):
            break
        if not depth_vevent or ":" not in line:
            continue

        name, _, value = line.partition(":")
        params = name.split(";")
        key = params[0].upper()
        opts = dict(
            p.split("=", 1) for p in params[1:] if "=" in p
        )
        value = (
            value.replace("\\n", "\n")
            .replace("\\,", ",")
            .replace("\\;", ";")
            .replace("\\\\", "\\")
        ).strip()

        if key in ("DTSTART", "DTEND"):
            when, tz = _ics_time(value, opts.get("TZID"))
            event[key.lower()] = when
            if tz:
                event["timezone"] = tz
        elif key == "ORGANIZER":
            event["organizer"] = _ics_person(opts, value)
        elif key == "ATTENDEE":
            event["attendees"].append(_ics_person(opts, value))
        elif key in ("SUMMARY", "LOCATION", "DESCRIPTION", "URL", "STATUS", "UID"):
            if value:
                event[key.lower()] = value
    return event if event.get("dtstart") else {}


def _ics_time(value: str, tzid: Optional[str]) -> tuple[str, Optional[str]]:
    """
    `20260906T120000` + `TZID=Arab Standard Time` → `2026-09-06 12:00`.

    The TZID is kept as a label rather than resolved: Outlook emits Windows
    zone names, which `zoneinfo` does not know, and inventing an offset for
    one would silently move the meeting.
    """
    m = re.match(r"^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?$", value)
    if not m:
        return value, tzid
    y, mo, d, hh, mm, _, z = m.groups()
    if hh is None:
        return f"{y}-{mo}-{d}", None
    return f"{y}-{mo}-{d} {hh}:{mm}", "UTC" if z else tzid


def _ics_person(opts: dict, value: str) -> str:
    name = opts.get("CN", "").strip('"')
    addr = re.sub(r"(?i)^mailto:", "", value)
    return f"{name} <{addr}>" if name and name != addr else addr


# ── the note ───────────────────────────────────────────────────────────


def _slug(name: str, limit: int = 90) -> str:
    """A filename Obsidian and every filesystem will accept."""
    name = re.sub(r'[\\/:*?"<>|#^\[\]]+', " ", name)
    name = re.sub(r"[\x00-\x1f]+", " ", name)
    name = re.sub(r"\s+", " ", name).strip(" .")
    return (name[:limit].strip() or "untitled")


def _yaml(value: Any) -> str:
    """
    A small emitter instead of `yaml.safe_dump`: it quotes with `"` the way
    the rest of the vault does, and never line-wraps — pyyaml folds at 80
    columns, which puts a break inside a long subject or a wikilink.
    """
    if value is None or value == "":
        return '""'
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    text = str(value)
    if re.search(r'^[\s>|&*!%@`"\'\[\]{}#-]|[:#]\s|[\n"\\]|\s$', text) or text in (
        "true", "false", "null", "yes", "no",
    ):
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'
    return text


def _daily_link(when: datetime) -> str:
    """`[[2026-09-03-Thu|2026-09-03-Thu 09:24 am]]`, as the vault writes it."""
    stamp = when.strftime("%Y-%m-%d-%a")
    return f"[[{stamp}|{stamp} {when.strftime('%I:%M %p').lower()}]]"


class EmlNote:
    """
    One `.eml` → one markdown note.

        EmlNote("_attachments/Mail/invite.eml").show()      # preview
        EmlNote("_attachments/Mail/invite.eml").save()      # write it

    `save()` writes attachments to `_attachments/Mail/<note name>/` and
    rewrites the message's `cid:` images to embeds of those files.
    """

    def __init__(
        self,
        path: str,
        vault: Optional[str] = None,
        notes_dir: str = NOTES_DIR,
        mail_dir: str = MAIL_DIR,
        tags: tuple = ("mail",),
        prefer: str = "plain",
        attachments: bool = True,
        fold_quoted: bool = True,
    ):
        self.vault = vault or vault_root()
        self.notes_dir = notes_dir
        self.mail_dir = mail_dir
        self.tags = list(tags)
        self.prefer = prefer  # "plain" or "html"
        self.want_attachments = attachments
        self.fold_quoted = fold_quoted

        self.path = in_vault(path, self.vault)
        with open(self.path, "rb") as handle:
            self.msg = email.message_from_binary_file(handle, policy=email.policy.default)

        self.name = _slug(self._header("Subject") or os.path.basename(self.path)[:-4])
        self.assets: list[dict] = []
        self._cid: dict[str, str] = {}

    # ── headers ────────────────────────────────────────────────────────
    def _header(self, name: str) -> str:
        raw = self.msg.get(name)
        if not raw:
            return ""
        try:
            text = str(make_header(decode_header(str(raw))))
        except Exception:
            text = str(raw)
        return re.sub(r"\s+", " ", text).strip()

    @property
    def sent(self) -> Optional[datetime]:
        try:
            return email.utils.parsedate_to_datetime(self.msg.get("Date", ""))
        except Exception:
            return None

    # ── parts ──────────────────────────────────────────────────────────
    @staticmethod
    def _decode(part) -> str:
        """
        `get_content()` raises on the charsets mail servers invent, and
        Outlook lies (`charset=gb2312` over UTF-8 bytes). Fall back to the
        bytes and try the plausible encodings in turn.

        A part with no declared charset is the worse case, because it does
        not raise: the policy decodes it as us-ascii with `errors="replace"`,
        so the text comes back looking fine apart from a scatter of U+FFFD
        where the CJK and Arabic used to be. Treat that as a failure too.
        """
        try:
            text = part.get_content()
            if "�" not in text:
                return text
        except Exception:
            pass
        raw = part.get_payload(decode=True) or b""
        for codec in ("utf-8", "cp1252", "gb18030", "latin-1"):
            try:
                return raw.decode(codec)
            except UnicodeDecodeError:
                continue
        return raw.decode("utf-8", "replace")

    def _walk(self) -> tuple[list, list, list]:
        bodies, calendars, files = [], [], []
        for part in self.msg.walk():
            if part.get_content_maintype() == "multipart":
                continue
            ctype = part.get_content_type()
            disposition = (part.get_content_disposition() or "").lower()
            if ctype == "text/calendar":
                calendars.append(part)
            elif ctype in ("text/plain", "text/html") and disposition != "attachment":
                bodies.append(part)
            else:
                files.append(part)
        return bodies, calendars, files

    def _extract(self, files: list) -> None:
        """Write attachments beside the note and index them by Content-ID."""
        if not (self.want_attachments and files):
            return
        folder = os.path.join(self.vault, self.mail_dir, self.name)
        for n, part in enumerate(files, 1):
            payload = part.get_payload(decode=True)
            if not payload:
                continue
            raw_name = part.get_filename()
            try:
                raw_name = str(make_header(decode_header(raw_name))) if raw_name else ""
            except Exception:
                pass
            ext = (part.get_content_subtype() or "bin").split("+")[0]
            filename = _slug(raw_name or f"part-{n}.{ext}", limit=60)
            if "." not in filename:
                filename = f"{filename}.{ext}"

            os.makedirs(folder, exist_ok=True)
            target = os.path.join(folder, filename)
            with open(target, "wb") as handle:
                handle.write(payload)

            relative = f"{self.mail_dir}/{self.name}/{filename}"
            self.assets.append(
                {
                    "path": relative,
                    "type": part.get_content_type(),
                    "bytes": len(payload),
                    "inline": (part.get_content_disposition() or "") == "inline",
                }
            )
            cid = (part.get("Content-ID") or "").strip("<> ")
            if cid:
                self._cid[cid] = relative

    # ── body ───────────────────────────────────────────────────────────
    def _body(self, bodies: list) -> str:
        plain = [p for p in bodies if p.get_content_type() == "text/plain"]
        rich = [p for p in bodies if p.get_content_type() == "text/html"]
        order = (plain, rich) if self.prefer == "plain" else (rich, plain)

        for group in order:
            for part in group:
                text = self._decode(part).strip()
                if not text:
                    continue
                if part.get_content_type() == "text/html":
                    return HtmlToMarkdown(self._cid).convert(text)
                return self._from_plain(text)
        return ""

    @staticmethod
    def _from_plain(text: str) -> str:
        text = text.replace("\r\n", "\n").replace("\u00a0", " ")
        # A hard-wrapped paragraph renders as one line per source line in
        # Obsidian's reading view, so unwrap it; keep the breaks that follow
        # a short line, which is where lists and signatures live.
        out, buffer = [], []
        for line in text.split("\n"):
            stripped = line.rstrip()
            joinable = (
                buffer
                and stripped
                and len(buffer[-1]) > 60
                and not re.match(r"^\s*([-*>#\d]|\w+:)", stripped)
            )
            if joinable:
                buffer[-1] = f"{buffer[-1]} {stripped.lstrip()}"
            elif stripped:
                buffer.append(stripped)
            else:
                out.append("\n".join(buffer))
                buffer = []
        out.append("\n".join(buffer))
        return re.sub(r"\n{3,}", "\n\n", "\n\n".join(o for o in out if o)).strip()

    # Outlook, Gmail and mutt each mark the quoted tail differently.
    _QUOTED = re.compile(
        r"""^(?:
              [-_]{2,}\s*(?:Original\ Message|Forwarded\ message)\s*[-_]{2,}
            | \*{0,2}From:\*{0,2}\s.+\n\*{0,2}(?:Sent|Date):\*{0,2}\s
            | On\ .{4,80}\ wrote:\s*$
            | >\ .*
          )""",
        re.MULTILINE | re.VERBOSE | re.IGNORECASE,
    )

    def _fold_quoted(self, body: str) -> str:
        """The reply chain is context, not content. Collapse it so the new
        message is what the note opens with."""
        if not self.fold_quoted:
            return body
        match = self._QUOTED.search(body)
        if not match or match.start() < 40:
            return body
        head, tail = body[: match.start()].rstrip(), body[match.start() :].strip()
        if len(tail) < 80:
            return body
        quoted = "\n".join(f"> {ln}" if ln else ">" for ln in tail.splitlines())
        return f"{head}\n\n> [!quote]- Earlier in the thread\n{quoted}"

    # ── assembly ───────────────────────────────────────────────────────
    def build(self) -> str:
        bodies, calendars, files = self._walk()
        self._extract(files)  # first: the body needs the cid map
        body = self._fold_quoted(self._body(bodies))
        event = {}
        for part in calendars:
            event = parse_ics(self._decode(part))
            if event:
                break

        sent = self.sent
        now = datetime.now()
        subject = self._header("Subject") or "(no subject)"

        meta: dict[str, Any] = {
            "created_on": _daily_link(now),
            "updated_on": _daily_link(now),
            "tags": self.tags + (["meeting"] if event else []),
            "id": self.name,
            "name": self.name,
            "aliases": [],
            "date": sent.strftime("%Y-%m-%d") if sent else "",
            "subject": subject,
            "from": self._header("From"),
            "to": self._header("To"),
            "cc": self._header("Cc"),
            "sent_at": sent.strftime("%Y-%m-%d %H:%M") if sent else "",
            "message_id": self._header("Message-Id").strip("<>"),
            "source": os.path.relpath(self.path, self.vault),
            "attachments": [a["path"] for a in self.assets if not a["inline"]],
        }
        if event:
            meta.update(
                {
                    "meeting_start": event.get("dtstart", ""),
                    "meeting_end": event.get("dtend", ""),
                    "timezone": event.get("timezone", ""),
                    "location": event.get("location", ""),
                    "organizer": event.get("organizer", ""),
                    "attendees": event.get("attendees", []),
                }
            )

        lines = ["---"]
        for key, value in meta.items():
            if isinstance(value, list):
                lines.append(f"{key}:" if value else f"{key}: []")
                lines += [f"  - {_yaml(v)}" for v in value]
            else:
                lines.append(f"{key}: {_yaml(value)}")
        lines += ["---", "", f"# {subject}", ""]

        who = self._header("From") or "unknown sender"
        when = sent.strftime("%a %d %b %Y, %H:%M") if sent else "date unknown"
        lines += ["> [!info] Message", f"> **From** {who} · {when}"]
        if meta["to"]:
            lines.append(f"> **To** {meta['to']}")
        if meta["cc"]:
            lines.append(f"> **Cc** {meta['cc']}")
        lines.append("")

        if event:
            lines += ["> [!calendar] " + event.get("summary", "Meeting")]
            for label, key in (
                ("When", "dtstart"),
                ("Until", "dtend"),
                ("Where", "location"),
                ("Organiser", "organizer"),
            ):
                if event.get(key):
                    suffix = (
                        f" ({event['timezone']})"
                        if key == "dtstart" and event.get("timezone")
                        else ""
                    )
                    lines.append(f"> **{label}** {event[key]}{suffix}")
            if event.get("attendees"):
                lines.append("> **Attendees** " + ", ".join(event["attendees"]))
            lines.append("")

        lines += [body or "*No text body — see attachments.*", ""]

        inline = [a for a in self.assets if a["inline"]]
        loose = [a for a in self.assets if not a["inline"]]
        if loose or inline:
            lines += ["## Attachments", ""]
            for asset in loose + inline:
                size = f"{asset['bytes'] / 1024:.0f} KB"
                note = " *(inline)*" if asset["inline"] else ""
                lines.append(f"- [[{asset['path']}]] — {asset['type']}, {size}{note}")
            lines.append("")

        lines += ["## Notes", "", "- "]
        return "\n".join(lines).rstrip() + "\n"

    # ── output ─────────────────────────────────────────────────────────
    def markdown(self) -> str:
        return self.build()

    def show(self):
        """Rendered in a notebook, printed anywhere else — the vault venv
        has no IPython, so the import cannot be assumed."""
        text = self.build()
        try:
            from IPython.display import Markdown  # type: ignore

            return Markdown(text)
        except ImportError:
            print(text)
            return None

    def save(self, path: Optional[str] = None, overwrite: bool = False) -> str:
        target = path or os.path.join(self.vault, self.notes_dir, f"{self.name}.md")
        if not os.path.isabs(target):
            target = os.path.join(self.vault, target)
        text = self.build()  # before the exists check: it writes the assets
        if os.path.exists(target) and not overwrite:
            print(f"skipped (exists) {os.path.relpath(target, self.vault)}")
            return target
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "w", encoding="utf-8") as handle:
            handle.write(text)
        print(
            f"wrote {os.path.relpath(target, self.vault)} "
            f"({len(text)} chars, {len(self.assets)} attachments)"
        )
        return target


class MailImport:
    """
    Every `.eml` in a folder.

        MailImport().show()            # what is there, and what it would name
        MailImport().save_all()        # import the lot, skipping what exists
    """

    def __init__(self, vault: Optional[str] = None, mail_dir: str = MAIL_DIR, **options):
        self.vault = vault or vault_root()
        self.mail_dir = mail_dir
        self.options = options

    def files(self) -> list[str]:
        folder = os.path.join(self.vault, self.mail_dir)
        if not os.path.isdir(folder):
            return []
        return sorted(
            os.path.join(folder, f)
            for f in os.listdir(folder)
            if f.lower().endswith(".eml")
        )

    def notes(self) -> list[EmlNote]:
        return [
            EmlNote(f, vault=self.vault, mail_dir=self.mail_dir, **self.options)
            for f in self.files()
        ]

    def show(self):
        notes = self.notes()
        if not notes:
            print(f"No .eml files in {self.mail_dir}/")
            return None
        rows = ["| Date | From | Subject | Note |", "| --- | --- | --- | --- |"]
        for note in notes:
            sent = note.sent
            rows.append(
                "| {} | {} | {} | `{}.md` |".format(
                    sent.strftime("%Y-%m-%d") if sent else "?",
                    note._header("From").replace("|", "\\|")[:40],
                    note._header("Subject").replace("|", "\\|")[:60],
                    note.name,
                )
            )
        table = "\n".join(rows)
        try:
            from IPython.display import Markdown  # type: ignore

            return Markdown(table)
        except ImportError:
            print(table)
            return None

    def save_all(self, overwrite: bool = False) -> list[str]:
        written = [note.save(overwrite=overwrite) for note in self.notes()]
        print(f"\n{len(written)} message(s) processed.")
        return written
