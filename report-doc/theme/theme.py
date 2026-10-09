# -*- coding: utf-8 -*-
"""
문서 양식 토큰 — 색·서체의 단일 출처.

theme.css 의 :root 변수와 이 파일의 상수는 같은 값이어야 한다.
SVG 도해(figures.py)는 CSS 변수를 못 읽으므로 이 파일에서 값을 가져간다.
빌드 스크립트와 무관하게 다른 프로젝트에서도 통째로 들고 가서 쓴다.

    from theme import theme as T
    T.ensure_fonts()                      # 빌드 전 한 번
    CSS(filename=T.CSS)                   # WeasyPrint
    T.FONT, T.MONO, T.PAL, T.INK ...      # 도해
"""
import os
import pathlib
import shutil
import subprocess

HERE = pathlib.Path(__file__).resolve().parent
CSS = str(HERE / "theme.css")
FONT_DIR = HERE / "fonts"

# ── 서체 ───────────────────────────────────────────────────
# Pretendard 는 라틴·한글을 한 서체로 덮는다. 고정폭은 JetBrains Mono 를 쓰되
# 한글이 없으므로 Pretendard 를 폴백으로 둔다 — 폴백이 없으면 fontconfig 가
# 중국어 폰트를 물어 와 도해 안의 한글만 서체가 어긋난다.
FONT = "Pretendard TT, sans-serif"      # theme.css 의 @font-face 이름과 같다(TTF 변환본)
MONO = "JetBrains Mono, Pretendard TT, monospace"

# ── 잉크 ───────────────────────────────────────────────────
INK = "#1d1d1f"      # 본문
INK2 = "#3a3a3f"     # 보조 본문
INK3 = "#6e6e73"     # 설명·캡션
MUTED = "#8e8e93"    # 머리글·쪽번호
LINE = "#d2d2d7"     # 구분선
LINE2 = "#e5e5ea"    # 옅은 구분선
PANEL = "#f5f5f7"    # 패널 바탕
PANEL2 = "#fafafc"   # 더 옅은 패널
ACCENT = "#0a5bbf"   # 강조

# ── 구간 색 (배경, 선, 글자) ───────────────────────────────
ITAM, SEC, MON, DMZ, DATA, STOR = (
    "#1f7a3d", "#9a5a00", "#6e3aa3", "#0a5bbf", "#b3261e", "#1f6f80")
PAL = {
    "itam": ("#e6f4ea", "#b7dcc3", ITAM),
    "sec":  ("#fff1e0", "#f2cf9a", SEC),
    "mon":  ("#f3ebfa", "#d5bde9", MON),
    "dmz":  ("#e6f0fb", "#b6d0f2", DMZ),
    "data": ("#fde9e8", "#f2b8b4", DATA),
    "stor": ("#e4f3f6", "#b1dbe3", STOR),
    "bb":   ("#eef0f3", "#cfd4db", "#4a5262"),
    "ext":  ("#f5f6f8", "#d5dae1", "#5c6470"),
}

# ── 콜아웃 (배경, 선, 글자) ────────────────────────────────
WHY = ("#e9f1fb", "#c2d8f3", ACCENT)
WARN = ("#fdeceb", "#f3c1bc", DATA)
REC = ("#e8f4ec", "#bfdcc8", ITAM)
CHECK = ("#fff5df", "#efd79c", "#7a5200")


def ensure_fonts():
    """동봉한 서체를 fontconfig 에 등록한다. 이미 등록돼 있으면 아무것도 하지 않는다.

    theme.css 의 @font-face 만으로도 본문은 그려지지만, 인라인 SVG 의 text 는
    fontconfig 경로를 타는 렌더러가 있어 시스템 등록을 함께 해 둔다."""
    dst = pathlib.Path.home() / ".local" / "share" / "fonts" / "netseg-theme"
    need = False
    dst.mkdir(parents=True, exist_ok=True)
    for f in FONT_DIR.glob("*.[ot]tf"):
        t = dst / f.name
        if not t.exists() or t.stat().st_size != f.stat().st_size:
            shutil.copy2(f, t)
            need = True
    if need:
        subprocess.run(["fc-cache", "-f", str(dst)], check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return str(dst)


def check():
    """등록 확인용. 두 서체가 fc-list 에 보이면 True."""
    out = subprocess.run(["fc-list", ":family"], capture_output=True, text=True).stdout
    return ("Pretendard" in out) and ("JetBrains Mono" in out)
