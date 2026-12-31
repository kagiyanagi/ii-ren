#!/usr/bin/env python3
"""The Settings search index, built outside the shell and kept until a page changes.

SearchRegistry used to read every settings page and split some 10000 texts into words in the
shell's own JS engine each time Settings opened, which held the UI thread for ~3 s under the
window. The pages only change on an update, so this does it once, into the cache.

Usage: search_index.py <shell root> <pages JSON> <language> <presets dir> [translations dir...]
Prints JSON lines small enough to take one per frame. Every text a score reads is numbered:
`texts` holds them normalized, `words`/`holders` the texts each word is in (space-joined),
and `t` on a section, control, landmark or page names its own; text 0 is the empty one.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import sys
import unicodedata
from pathlib import Path

import search_landmarks

CONFIGS = search_landmarks.CONFIGS
VERSION = 1
LINE_BYTES = 60000

# Results are live QML clones, so only compact, semantic controls belong here. Layouts and
# informational surfaces repeat their descendants or lean on ids of their page.
CONTROLS = (
    "ConfigSwitch", "ConfigSpinBox", "ConfigSelectionArray", "ConfigTextField",
    "ConfigSlider", "ConfigComboBox", "ConfigLightDarkToggle", "ConfigSubpageRow",
)
TITLE_PROPS = ("text", "title", "tooltip", "value", "placeholderText", "description", "summary")

BLOCK_RE = re.compile(r"(?<![A-Za-z0-9_])(ContentSection|ContentSubsection|" + "|".join(CONTROLS) + r")\s*\{")
ID_RE = re.compile(r"\bid\s*:\s*([A-Za-z_]\w*)", re.A)
NAME_RE = re.compile(r"\w+", re.A)
TR_RE = re.compile(r'Translation\.tr\(\s*"((?:\\.|[^"\\])*)"\s*\)')
QUOTED_RE = re.compile(r'"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'')
CONFIG_PAGE_RE = re.compile(r"\bconfigPage\s*:", re.A)
# `!LockTarget.login ? tr("A") : tr("B")`: the lock's name first, as a result opens the lock's page.
LOGIN_ONLY_RE = re.compile(r'!LockTarget\.login\s*\?\s*Translation\.tr\([^()]*\)\s*:\s*Translation\.tr\(\s*"([^"]+)"')
PROPERTY_RES = {
    prop: tuple(re.compile(prop + tail) for tail in (
        r"""\s*:\s*(?:![\w.]+\s*\?\s*)?Translation\.tr\(\s*["']([^"']+)["']\s*\)""",
        r'\s*:\s*"([^"]+)"', r"\s*:\s*'([^']+)'"))
    for prop in {*TITLE_PROPS, "icon"}
}


def extract_property(block: str, prop: str) -> str:
    for pattern in PROPERTY_RES[prop]:
        m = pattern.search(block)
        if m:
            return m.group(1)
    return ""


# ── Words, exactly as SearchRegistry.normalize()/tokenize() read them ──────

SPLIT_RE = re.compile(r"[^a-z0-9ı_\-./']+")
JOIN_RE = re.compile(r"[_\-./']+")
MARKS_RE = re.compile("[\u0300-\u036f]")


def normalize(text: str) -> str:
    return MARKS_RE.sub("", unicodedata.normalize("NFKD", text.lower()))


def tokenize(normalized: str) -> list[str]:
    """The words of a text, words joined by "-" also whole, and neighbours joined:
    "Wi-Fi" is wi, fi and wifi; "Lock screen" also answers "lockscreen"."""
    out: list[str] = []
    previous = ""
    for chunk in SPLIT_RE.split(normalized):
        parts = [p for p in JOIN_RE.split(chunk) if p]
        if not parts:
            continue
        joined = "".join(parts)
        out += [p for p in parts if len(p) > 1]
        if len(parts) > 1 and len(joined) > 1:
            out.append(joined)
        if previous:
            out.append(previous + joined)
        previous = joined
    return out


class Texts:
    """Every text a score reads, numbered, with the words each one holds."""

    def __init__(self):
        self.numbers = {"": 0}
        self.tokens: list[list[str]] = [[]]
        self.shown: set[int] = set()

    def number(self, text: str) -> int:
        """Of a text as the pages show it."""
        n = self.context(text)
        self.shown.add(n)
        return n

    def context(self, text: str) -> int:
        """Of a control's label under its headings, which no page shows as one text."""
        norm = normalize(text)
        if norm not in self.numbers:
            self.numbers[norm] = len(self.tokens)
            self.tokens.append(list(dict.fromkeys(tokenize(norm))))
        return self.numbers[norm]

    def holders(self) -> dict[str, list[int]]:
        """A query is matched against words the pages show: the joints of a context
        ("mode background") add nothing the two words themselves do not score."""
        found: dict[str, list[int]] = {t: [] for n in sorted(self.shown) for t in self.tokens[n]}
        for n, tokens in enumerate(self.tokens):
            for t in tokens:
                if t in found:
                    found[t].append(n)
        return found


# ── Sections ───────────────────────────────────────────────────────────────


class Source:
    """One settings file, its blocks found in a single pass."""

    def __init__(self, text: str):
        self.text = text
        code = search_landmarks.strip_comments(text)
        self.masked = search_landmarks.mask_strings(code)
        # Template strings stay: their ${...} is code that can name an id.
        self.code = QUOTED_RE.sub(lambda m: " " * len(m.group(0)), code)
        self.ids = set(ID_RE.findall(self.masked))
        self.imports = "".join(line.strip() + "\n" for line in text.split("\n") if line.strip().startswith("import "))
        closer: dict[int, int] = {}
        stack: list[int] = []
        for m in re.finditer(r"[{}]", self.masked):
            if m.group(0) == "{":
                stack.append(m.start())
            elif stack:
                closer[stack.pop()] = m.end()
        self.blocks: dict[str, list[tuple[int, int, int]]] = {}
        for m in BLOCK_RE.finditer(self.masked):
            brace = m.end() - 1
            self.blocks.setdefault(m.group(1), []).append((m.start(), brace + 1, closer.get(brace, len(text))))
        # The shell cuts the source by UTF-16 units; only an astral character tells them apart.
        self.astral = [i for i, ch in enumerate(text) if ord(ch) > 0xFFFF]

    def unit(self, offset: int) -> int:
        return offset + sum(1 for i in self.astral if i < offset)

    def within(self, kind: str, start: int, end: int):
        """The outermost blocks of a type inside a range: (start, inner start, end)."""
        for block in self.blocks.get(kind, []):
            if block[0] >= start and block[2] <= end:
                yield block
                start = block[2]

    def controls(self, start: int, end: int, skip: list[tuple[int, int]] = ()):
        """(label, everything else it says, start, end) of each control a result can clone."""
        for kind in CONTROLS:
            for a, inner, b in self.within(kind, start, end):
                if any(a >= s and b <= e for s, e in skip):
                    continue
                body = self.text[inner:b - 1]
                # A row wired by an `onClicked` closure usually names ids of its page;
                # a declarative configPage is self-contained.
                if kind == "ConfigSubpageRow" and not CONFIG_PAGE_RE.search(body):
                    continue
                # A clone cannot reach ids its page or its siblings declare.
                own = set(ID_RE.findall(self.masked[inner:b - 1]))
                if (self.ids - own) & set(NAME_RE.findall(self.code[inner:b - 1])):
                    continue
                label = next(filter(None, (extract_property(body, p) for p in TITLE_PROPS)), "")
                # Its tooltip, description and option names ("Islands" on Dock style).
                extra = " · ".join(dict.fromkeys(s for s in TR_RE.findall(body) if s != label))
                yield label, extra, self.unit(a), self.unit(b)

    def sections(self):
        """(title, icon, controls, [(title, icon, controls)]) of each section. One whose title
        is computed has none in the source, and would head results no page shows."""
        for _, inner, end in self.within("ContentSection", 0, len(self.text)):
            title = extract_property(self.text[inner:end - 1], "title")
            if not title:
                continue
            subs = list(self.within("ContentSubsection", inner, end - 1))
            yield (title, extract_property(self.text[inner:end - 1], "icon"),
                   list(self.controls(inner, end - 1, [(a, b) for a, _, b in subs])),
                   [(extract_property(self.text[i:b - 1], "title"), extract_property(self.text[i:b - 1], "icon"),
                     list(self.controls(i, b - 1))) for _, i, b in subs])


def page_files(shell_root: str, pages: list[dict], discovered: list[dict]) -> list[tuple[str, str, str]]:
    """(file, page id, sub-page) of everything to index, in the order the pages list it."""
    configs = shell_root + CONFIGS
    files = []
    for p in pages:
        # A page drawn with tiles and previews can have its options indexed through
        # `searchSources` alone; a clone could not resolve the ids its own file names.
        if p.get("searchComponent") is not False:
            files.append((shell_root + p["component"], p["id"], ""))
        files += [(configs + sub, p["id"], sub) for sub in p.get("subPages") or []]
        # Progressive sections live outside the page file but are no sub-page, unless the
        # source stands in for one (`searchSubPages`).
        files += [(configs + src, p["id"], (p.get("searchSubPages") or {}).get(src, ""))
                  for src in p.get("searchSources") or []]
    return files + [(configs + d["subPage"], d["pageId"], d["subPage"]) for d in discovered]


# ── The index ──────────────────────────────────────────────────────────────


def translator(language: str, dirs: list[str]):
    """Translation.tr(): the shell's catalogue first, then the generated one."""
    catalogues = []
    for d in dirs:
        try:
            catalogues.append(json.loads((Path(d) / f"{language}.json").read_text(encoding="utf-8")))
        except (OSError, ValueError):
            pass

    def tr(key: str) -> str:
        text = next((c[key].strip() for c in catalogues if c.get(key)), key)
        return text[:-len("/*keep*/")].strip() if text.endswith("/*keep*/") else text

    return tr


def chunks(entries, size=lambda e: len(json.dumps(e, ensure_ascii=False))):
    batch, held = [], 0
    for entry in entries:
        batch.append(entry)
        held += size(entry)
        if held >= LINE_BYTES:
            yield batch
            batch, held = [], 0
    if batch:
        yield batch


def build(shell_root: str, pages_json: str, language: str, dirs: list[str]):
    """The lines of the index."""
    tr = translator(language, dirs)
    all_pages = json.loads(pages_json)
    pages = [p for p in all_pages if p.get("searchable") is not False]
    by_id = {p["id"]: p for p in all_pages}
    texts = Texts()
    number = texts.number

    blocks: dict = {}
    discovered: list[dict] = []
    crawled = search_landmarks.crawl(shell_root, pages, blocks, discovered)

    def control(entry, context: str) -> dict:
        label, extra, start, end = entry
        t = [number(label), texts.context(context + " " + label)]
        if extra:
            number(extra)
            t.append(texts.context(label + " " + extra))
        return {"text": label, "sourceStart": start, "sourceEnd": end, "t": t}

    sections, imports = [], {}
    sources: dict[str, Source] = {}
    for path, page_id, sub_page in page_files(shell_root, pages, discovered):
        if path not in sources:
            try:
                sources[path] = Source(Path(path).read_text(encoding="utf-8"))
            except OSError:
                continue
        page = by_id.get(page_id) or {}
        for key, icon, controls, subs in sources[path].sections():
            title = tr(key)
            # The page's name and aliases describe everything on it, so each section carries them.
            names = dict.fromkeys([key, *(s[0] for s in subs if s[0]), page.get("name") or "", *(page.get("aliases") or [])])
            imports[path] = sources[path].imports
            sections.append({
                "pageId": page_id, "subPage": sub_page, "title": title, "icon": icon, "sourceKey": path,
                "t": number(title), "about": [number(tr(n)) for n in names if n],
                "items": [control(c, title) for c in controls],
                "subsections": [{"title": s, "icon": i, "t": number(s), "items": [control(c, title + " " + s) for c in own]}
                                for s, i, own in subs],
            })

    login_only = {key for source in (Path(shell_root) / CONFIGS).rglob("*.qml")
                  for key in LOGIN_ONLY_RE.findall(source.read_text(encoding="utf-8"))}
    landmarks = []
    for lm in crawled:
        if lm["key"] in login_only and "Login" not in lm["subPage"]:
            continue
        text = tr(lm["key"])
        sub_title = tr(lm["subPageTitle"]) if lm["subPageTitle"] else ""
        page_name = tr((by_id.get(lm["pageId"]) or {}).get("name") or "")
        landmarks.append({
            "pageId": lm["pageId"], "subPage": lm["subPage"], "text": text, "subPageTitle": sub_title,
            "block": lm.get("block", ""),
            "t": [number(text), number(lm["key"]), texts.context(f"{page_name} {sub_title} {text}")],
        })
        number(sub_title)

    named = {p["id"]: {"names": [number(tr(p.get("name") or "")), number(p.get("name") or "")],
                       "aliases": [number(a) for a in p.get("aliases") or []],
                       "known": [number(tr(a)) for a in p.get("aliases") or []]} for p in all_pages}

    for batch in chunks(sections):
        yield {"sections": batch}
    for batch in chunks(landmarks):
        yield {"landmarks": batch}
    for batch in chunks(blocks.items()):
        yield {"blocks": dict(batch)}
    for batch in chunks(texts.numbers):
        yield {"texts": batch}
    # In the order the shell compares strings, for it to search by halves.
    for batch in chunks(sorted((w, " ".join(map(str, ns))) for w, ns in texts.holders().items())):
        yield {"words": [w for w, _ in batch], "holders": [h for _, h in batch]}
    yield {"imports": imports}
    yield {"pages": named}


def cache_key(shell_root: str, pages_json: str, language: str, dirs: list[str]) -> str:
    digest = hashlib.sha256(f"{VERSION}\n{language}\n{pages_json}\n".encode())
    files = [Path(__file__), Path(search_landmarks.__file__), *(Path(d) / f"{language}.json" for d in dirs)]
    # The crawl reads settings files only, so nothing else can make the index stale.
    for d, _, names in sorted(os.walk(shell_root + "modules/settings")):
        files += [Path(d, n) for n in sorted(names) if n.endswith(".qml")]
    for f in files:
        try:
            st = os.stat(f)
            digest.update(f"{f}:{st.st_size}:{st.st_mtime_ns}\n".encode())
        except OSError:
            digest.update(f"{f}:-\n".encode())
    return digest.hexdigest()


def main(argv: list[str]) -> int:
    if len(argv) < 5:
        print(__doc__, file=sys.stderr)
        return 2
    args = (argv[1].rstrip("/") + "/", argv[2], argv[3], argv[5:])
    # The user's own, so never part of what is kept.
    presets = {"complete": True, "presets": sorted(p.stem for p in Path(argv[4]).glob("*.json"))}
    last = json.dumps(presets, ensure_ascii=False) + "\n"
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "quickshell" / "settings-search-index.jsonl"
    key = cache_key(*args)
    try:
        with cache.open("rb") as f:
            if f.readline().strip() == key.encode():
                sys.stdout.buffer.write(f.read() + last.encode())
                return 0
    except OSError:
        pass
    body = "".join(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n" for line in build(*args))
    try:
        cache.parent.mkdir(parents=True, exist_ok=True)
        partial = cache.with_suffix(f".{os.getpid()}.tmp")
        partial.write_text(key + "\n" + body, encoding="utf-8")
        partial.replace(cache)
    except OSError:
        pass
    sys.stdout.write(body + last)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
