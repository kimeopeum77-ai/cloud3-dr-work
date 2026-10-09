# -*- coding: utf-8 -*-
"""
3차 프로젝트 계획 문서 빌드 — 업무분배표 · 작업 지시서 · AWS 초심자 가이드

    문서.md --(build.py)--> 문서.pdf

조판 양식은 2조 기술문서 공통 양식(_theme · COVER.md)을 그대로 쓴다. 후처리는
DB 인프라 기술문서 빌드(db/db-doc/build.py)에서 가져왔다. 이 문서들은 모델 값 ·
명령 기대값을 싣지 않으므로 DB 문서의 원고 감사(하드코딩 · 기대값 · 도해)는 두지 않는다.

표지 값은 원고 머리 표에서 읽는다.
    문서명 · 문서 번호 · 대상 · 환경 · 작성일 · 담당     — 표지 정보 표
    표지 분야 · 표지 제목 · 표지 표시 · 표지 구성        — eyebrow · h1 · owner · sub

사용법:
    python3 build.py <문서.md> [출력.pdf]
"""

import html as _html
import os
import re
import sys

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
CSS = os.path.join(HERE, "doc.css")
BODY_START = re.compile(r"^# 1\. ", re.M)

KIND = {                        # 펜스 언어 → 블록 라벨 · 클래스
    "bash": ("셸", "cmd"),
    "sql":  ("SQL", "cmd"),
    "json": ("JSON", "cmd"),
    "python": ("Python", "cmd"),
    "":     ("", "cmd out"),
}

# 문단 머리의 굵은 라벨 → 콜아웃 종류. 목록과 정확히 일치할 때만 상자로 바꾼다.
CALLOUT = {
    "why":   ["설계 의도", "산정 근거", "판단 근거", "배정 원칙", "원칙"],
    "warn":  ["감수하는 위험", "유의 사항", "금지 사항"],
    "rec":   ["권장", "기준"],
    "check": ["완료 기준", "확인"],
}
CALLOUT_OF = {lbl: k for k, v in CALLOUT.items() for lbl in v}


def wrap_cmd_blocks(body):
    pat = re.compile(r'<pre><code(?: class="language-([a-z]+)")?>(.*?)</code></pre>', re.S)

    def rep(m):
        label, cls = KIND.get(m.group(1) or "", ("", "cmd"))
        lines = m.group(2).rstrip("\n").split("\n")
        if len(lines) > 26:
            cls += " long"
        head = f'<div class="who">{label}</div>' if label else ""
        return f'<div class="{cls}">{head}<pre>' + "\n".join(lines) + "</pre></div>"
    return pat.sub(rep, body)


def make_callouts(body):
    pat = re.compile(
        r"<p><strong>(.*?)</strong>(.*?)</p>"
        r"(?:\s*(<ul>.*?</ul>|<ol>.*?</ol>))?", re.S)

    def rep(m):
        label = re.sub(r"<[^>]+>", "", m.group(1)).strip()
        kind = CALLOUT_OF.get(label)
        if not kind:
            return m.group(0)
        rest = m.group(2).lstrip(" —-–").strip()
        inner = (f"<p>{rest}</p>" if rest else "") + (m.group(3) or "")
        if not inner:
            return m.group(0)
        return f'<div class="box {kind}"><span class="t">{m.group(1)}</span>{inner}</div>'
    return pat.sub(rep, body)


# 어절 묶음 — 조판기가 word-break:keep-all 을 구현하지 않아 음절에서 줄이 끊긴다.
WJ = "⁠"
SKIP = re.compile(r"<(pre|code|svg)\b.*?</\1>", re.S)
HANGUL_PAIR = re.compile(r"(?<=[가-힣])(?=[가-힣])|(?<=\d)(?=[가-힣])|(?<=[A-Z]\.)(?=\d)")


def join_words(html):
    def one(chunk):
        out, last = [], 0
        for m in re.finditer(r"<[^>]+>", chunk):
            out.append(HANGUL_PAIR.sub(WJ, chunk[last:m.start()]))
            out.append(m.group(0))
            last = m.end()
        out.append(HANGUL_PAIR.sub(WJ, chunk[last:]))
        return "".join(out)

    out, last = [], 0
    for m in SKIP.finditer(html):
        out.append(one(html[last:m.start()]))
        out.append(m.group(0))
        last = m.end()
    out.append(one(html[last:]))
    return "".join(out)


def code_breaks(body):
    """표 칸의 코드는 `_` `/` `.` `-` `,` `:` 뒤에서만 끊고, 문단 안의 짧은 코드는 한 줄로 묶는다."""
    def cell(m):
        return re.sub(r"<code>(.*?)</code>",
                      lambda c: "<code>" + re.sub(r"([_/.,:-])(?=[^&;<\s-])", r"\1<wbr>", c.group(1)) + "</code>",
                      m.group(0), flags=re.S)
    body = re.sub(r"<td>.*?</td>", cell, body, flags=re.S)

    def short(c):
        txt = _html.unescape(re.sub(r"<[^>]+>", "", c.group(1)))
        return f'<code class="nw">{c.group(1)}</code>' if len(txt) <= 30 else c.group(0)
    out, last = [], 0
    for m in re.finditer(r"<pre>.*?</pre>|<td>.*?</td>", body, re.S):
        out.append(re.sub(r"<code>(.*?)</code>", short, body[last:m.start()], flags=re.S))
        out.append(m.group(0))
        last = m.end()
    out.append(re.sub(r"<code>(.*?)</code>", short, body[last:], flags=re.S))
    return "".join(out)


def keep_leads(body):
    nxt = r'(?=\s*(?:<div class="cmd|<div class="box|<table|<ul>|<ol>))'
    return re.sub(r"<p>(?=(?:(?!</p>).)*</p>" + nxt + ")", '<p class="keep">', body, flags=re.S)


def mark_tables(body):
    """첫 칸이 짧은 항목 이름뿐인 표는 첫 칸을 접지 않고, 열이 다섯 이상이면 줄인다."""
    def rep(m):
        t = m.group(0)
        cls = []
        firsts = [re.sub(r"<[^>]+>", "", x) for x in re.findall(r"<tr>\s*<td>(.*?)</td>", t, re.S)]
        if firsts and all(len(_html.unescape(x)) <= 8 for x in firsts):
            cls.append("k")
        if t.count("<tr>") <= 11:
            cls.append("short")
        if t.count("<th") >= 5:
            t = t.replace("<table>", '<table class="tight">', 1)
        return t.replace("<table", f'<table data-k="{" ".join(cls)}"', 1) if cls else t
    return re.sub(r"<table>.*?</table>", rep, body, flags=re.S)


def split_source(text):
    m = BODY_START.search(text)
    return text[:m.start()], text[m.start():]


def parse_meta(head):
    meta = {}
    for line in head.split("\n"):
        m = re.match(r"^\|\s*([^|]+?)\s*\|\s*(.+?)\s*\|$", line)
        if m and "---" not in m.group(1) and m.group(1) != "항목":
            meta.setdefault(m.group(1), m.group(2))
    return meta


def to_html(md_text):
    import markdown
    md = markdown.Markdown(extensions=["tables", "fenced_code", "toc", "sane_lists"],
                           extension_configs={"toc": {"permalink": False, "toc_depth": "1-2"}})
    return md.convert(md_text), md.toc_tokens


def build_toc(tokens):
    out = []
    for it in tokens:
        out.append(f'<li class="l1"><a href="#{it["id"]}">{_html.escape(it["name"])}</a></li>')
        for c in it["children"]:
            out.append(f'<li class="l2"><a href="#{c["id"]}">{_html.escape(c["name"])}</a></li>')
    return '<div class="toc"><h1 class="nobreak" id="toc">목차</h1><ol>' + "".join(out) + "</ol></div>"


def span(tokens):
    ch = [int(m.group(1)) for t in tokens if (m := re.match(r"(\d+)\.", t["name"]))]
    ap = [m.group(1) for t in tokens if (m := re.match(r"부록 ([A-Z])\.", t["name"]))]
    out = f"{ch[0]}~{ch[-1]}장" if ch else ""
    if ap:
        out += f" · 부록 {ap[0]}~{ap[-1]}" if len(ap) > 1 else f" · 부록 {ap[0]}"
    return out or "—"


def cover(meta, tokens):
    rows = [("문서명", meta["문서명"]),
            ("문서 번호", meta.get("문서 번호") or "—"),
            ("대상", meta.get("대상") or "—"),
            ("수록", span(tokens)),
            ("환경", meta.get("환경") or "—"),
            ("작성", meta.get("담당") or "—"),
            ("일자", meta.get("작성일") or "—")]
    trs = "\n".join(f"      <tr><td>{k}</td><td>{_html.escape(v)}</td></tr>" for k, v in rows)
    title = _html.escape(meta.get("표지 제목", meta["문서명"])).replace(" / ", " <br>")
    return f"""
<div class="cover">
  <div class="cover-in">
    <div class="eyebrow">2조 기술문서 · {_html.escape(meta["표지 분야"])}</div>
    <h1>{title}</h1>
    <div class="owner">{_html.escape(meta["표지 표시"])}</div>
    <div class="rule"></div>
    <div class="sub">{_html.escape(meta["표지 구성"])}</div>
  </div>
  <div class="cover-meta">
    <table>
{trs}
    </table>
  </div>
</div>"""


def main():
    if len(sys.argv) not in (2, 3):
        raise SystemExit("사용법: python3 build.py <문서.md> [출력.pdf]")
    md_path = os.path.abspath(sys.argv[1])
    pdf_path = os.path.abspath(sys.argv[2]) if len(sys.argv) == 3 else os.path.splitext(md_path)[0] + ".pdf"

    with open(md_path, encoding="utf-8") as f:
        head, body = split_source(f.read())
    meta = parse_meta(head)
    body_html, tokens = to_html(body)

    for step in (wrap_cmd_blocks, make_callouts, mark_tables, code_breaks, keep_leads, join_words):
        body_html = step(body_html)

    doc = (f"<!DOCTYPE html><html lang='ko'><head><meta charset='utf-8'><title>{meta['문서명']}</title>"
           f"</head><body>{cover(meta, tokens)}{build_toc(tokens)}{body_html}</body></html>")
    with open(os.path.join(HERE, "out", os.path.basename(md_path)[:-3] + ".html"), "w", encoding="utf-8") as f:
        f.write(doc)

    from weasyprint import HTML, CSS as WCSS
    from weasyprint.text.fonts import FontConfiguration
    fc = FontConfiguration()
    HTML(string=doc, base_url=HERE).write_pdf(pdf_path, stylesheets=[WCSS(CSS, font_config=fc)], font_config=fc)
    import outline
    outline.clean(pdf_path)
    import pypdf
    print(f"[PDF] {pdf_path}  {len(pypdf.PdfReader(pdf_path).pages)}쪽  {os.path.getsize(pdf_path)/1024:.0f} KB")


if __name__ == "__main__":
    main()
