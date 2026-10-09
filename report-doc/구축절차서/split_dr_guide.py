# -*- coding: utf-8 -*-
"""3차_재해복구_구축가이드.md(전체본)를 담당자별 권으로 나눈다.

    python3 report-doc/구축절차서/split_dr_guide.py      # → 구축절차서/out_dr/*.md
공통 장(1 ~ 4 · 14 ~ 18)은 그대로, 단계 장(5 ~ 13)은 그 사람 카드만. 장 번호는 전체본과 같게 둔다.
"""
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "3차_재해복구_구축가이드.md")
OUT = os.path.join(HERE, "out_dr")
PEOPLE = {"A": ("문진중", "데이터"), "B": ("손두영", "신원 · 공급망"), "C": ("강성원", "플랫폼 · 관측"),
          "D": ("박승훈", "네트워크 · 전환"), "E": ("임성환", "기록 · 정리")}

src = open(SRC, encoding="utf-8").read()
head, body = src.split("\n---\n", 1)
chapters = re.split(r"(?m)^(?=# \d+\. )", body)
chapters = [c for c in chapters if c.strip()]


def chap_no(c):
    return int(re.match(r"# (\d+)\.", c).group(1))


def filter_stage(c, k):
    """단계 장: 머리말(첫 '## ' 전)과 내 카드만. 확장 표는 내 줄만."""
    parts = re.split(r"(?m)^(?=## )", c)
    intro, cards = parts[0], parts[1:]
    mine = [p for p in cards if re.match(rf"## {k}-\d+ ", p)]
    ext = [p for p in cards if p.startswith("## 확장 목표")]
    if ext:
        lines = ext[0].split("\n")
        keep = [l for l in lines if not l.startswith("| ") or l.startswith("| 번호") or l.startswith(f"| {k}-")]
        if any(l.startswith(f"| {k}-") for l in lines):
            mine.append("\n".join(keep))
    if not mine:
        return ""
    return intro + "".join(mine)


def filter_promise(c, name):
    out = []
    for l in c.split("\n"):
        if l.startswith("| ") and not l.startswith("| 약속") and "→" in l and name not in l and "전원" not in l:
            continue
        out.append(l)
    return "\n".join(out)


os.makedirs(OUT, exist_ok=True)
for k, (name, flow) in PEOPLE.items():
    h = head
    h = h.replace("| 문서명 | 3차 재해 복구 구축 가이드 — 구축 절차와 사람별 작업 카드 |",
                  f"| 문서명 | 3차 재해 복구 구축 가이드 — {name}({flow}) |")
    h = h.replace("| 문서 번호 | CLD-BUILD-DR |", f"| 문서 번호 | CLD-BUILD-DR-{k} |")
    h = h.replace("| 대상 | 3차 팀원 전원 — AWS 를 처음 쓰는 사람 기준 |", f"| 대상 | {name} — AWS 를 처음 쓰는 사람 기준 |")
    h = h.replace("| 표지 제목 | 3차 재해 복구 / 구축 가이드 |", f"| 표지 제목 | 3차 재해 복구 구축 가이드 / {k} {name} · {flow} |")
    h = h.replace("| 표지 표시 | 전원 — 1장에서 내 작업 번호를 찾고, 그 단계의 카드로 |",
                  f"| 표지 표시 | {name} — 내 카드만 단계 순서대로. 장 번호는 전체본과 같다 |")
    h = re.sub(r"^# .*$", f"# 3차 재해 복구 구축 가이드 — {name}({flow})", h, count=1, flags=re.M)
    parts = []
    n_cards = 0
    for c in chapters:
        no = chap_no(c)
        if 5 <= no <= 13:
            f = filter_stage(c, k)
            if f:
                n_cards += len(re.findall(rf"(?m)^## {k}-\d+ ", f))
                parts.append(f)
        elif no == 15:
            parts.append(filter_promise(c, name))
        elif no == 1:
            c = c.replace("이 한 권이 구축 절차서와 사람별 가이드를 겸한다.",
                          f"이 권은 {name}의 권이다 — 공통 장과 {name}의 작업 카드만 담았다. 다른 사람의 카드는 그 사람의 권이나 전체본에 있다. 장 번호는 전체본과 같아서 내 카드가 없는 단계의 장은 빠져 있다.")
            parts.append(c)
        else:
            parts.append(c)
    md = h + "\n---\n" + "".join(parts)
    out = os.path.join(OUT, f"3차_재해복구_구축가이드_{k}_{name}.md")
    open(out, "w", encoding="utf-8").write(md)
    print(k, name, "카드", n_cards, len(md))
