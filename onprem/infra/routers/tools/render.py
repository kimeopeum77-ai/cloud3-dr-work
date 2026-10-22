#!/usr/bin/env python3
"""matrix.yml → files/netseg-common.nft

  python3 tools/render.py          공통 파일을 다시 만든다
  python3 tools/render.py --check  공통 파일이 matrix.yml 과 같은지 본다(다르면 종료 코드 1)

PyYAML 만 쓴다(ansible-core 가 깔린 머신이면 이미 있다).
"""
import pathlib
import sys

import yaml

ROOT = pathlib.Path(__file__).resolve().parent.parent
MATRIX = ROOT / "matrix.yml"
NFT = ROOT / "files" / "netseg-common.nft"


def as_list(v):
    return v if isinstance(v, list) else [v]


class Matrix:
    def __init__(self, data):
        self.hosts = data["hosts"]
        self.groups = data["groups"]
        self.flows = sorted(data["flows"], key=lambda f: f["id"])
        ids = [f["id"] for f in self.flows]
        dup = {i for i in ids if ids.count(i) > 1}
        if dup:
            sys.exit(f"번호가 겹친다: {sorted(dup)}")
        gone = set(data.get("merged_into", {})) | set(data.get("retired", {}))
        if gone & set(ids):
            sys.exit(f"합치거나 지운 번호를 다시 썼다: {sorted(gone & set(ids))}")

    def addrs(self, ref):
        """이름 · 묶음 · 주소를 주소 목록으로 푼다. $ 묶음도 주소까지 푼다."""
        out = []
        for r in as_list(ref):
            r = str(r)
            if r in self.hosts:
                out += [str(a) for a in self.hosts[r]]
            elif r in self.groups:
                out += self.addrs(self.groups[r])
            else:
                out.append(r)
        return list(dict.fromkeys(out))

    def nft_set(self, ref):
        """nft 에 쓸 주소 표현 — $ 묶음 하나면 define 이름 그대로."""
        refs = as_list(ref)
        if len(refs) == 1 and str(refs[0]).startswith("$"):
            return str(refs[0])
        a = self.addrs(ref)
        if len(a) == 1 and a[0].startswith("!="):
            return a[0]
        return a[0] if len(a) == 1 else "{ " + ", ".join(a) + " }"


def ports_expr(ps):
    return str(ps[0]) if len(ps) == 1 else "{ " + ", ".join(str(p) for p in ps) + " }"


def nft_rules(m, at):
    """같은 (출발, 목적, proto, 포트) 는 한 줄로 — 주석에 번호를 모은다."""
    lines, index = [], {}
    for f in m.flows:
        if f["at"] != at:
            continue
        src, dst = m.nft_set(f["from"]), m.nft_set(f["to"])
        for proto in ("tcp", "udp"):
            if proto not in f:
                continue
            ps = ports_expr(f[proto])
            rule = f"ip saddr {src} ip daddr {dst} {proto} dport {ps} accept"
            if rule in index:
                index[rule]["ids"].append(f)
            else:
                index[rule] = {"ids": [f], "rule": rule}
                lines.append(index[rule])
    out = []
    for e in lines:
        nums = " · ".join(str(f["id"]) for f in e["ids"])
        names = " / ".join(f["name"] for f in e["ids"])
        out.append(f"    # {nums} {names}")
        out.append(f"    {e['rule']}")
    return out


def render_nft(m):
    defines = [k for k in m.groups if k.startswith("$")]
    head = [
        "# netseg-common.nft — 라우터 6대에 똑같이 들어간다(3차)",
        "# 손으로 고치지 않는다 — matrix.yml 을 고치고 tools/render.py 로 만든다",
        "# 규칙은 주소로만 쓴다. 구간 사이 통신은 나가는 라우터와 들어오는 라우터에서 같은 줄로 두 번 검사된다",
        "",
    ]
    for d in defines:
        head.append(f"define {d[1:]:<10} = {{ {', '.join(m.addrs(m.groups[d]))} }}")
    body = [
        "",
        "table inet netseg",
        "delete table inet netseg",
        "table inet netseg {",
        "  chain forward {",
        "    type filter hook forward priority filter; policy drop;",
        "    ct state established,related accept",
        "    ct state invalid drop",
        "",
        "    # ── 구간 사이 통신 — 번호 · 이름 · 근거는 matrix.yml",
        *nft_rules(m, "common"),
        "",
        "    # ── 인터넷 출구 — 나가는 곳은 rt-dmz 하나(다른 라우터의 기본 경로는 rt-dmz)",
        *nft_rules(m, "internet"),
        "",
        '    limit rate 10/second log prefix "netseg-drop " level info',
        "  }",
        "}",
    ]
    return "\n".join(head + body) + "\n"


def main():
    m = Matrix(yaml.safe_load(MATRIX.read_text(encoding="utf-8")))
    want = {NFT: render_nft(m)}
    if "--check" in sys.argv[1:]:
        bad = [p for p, t in want.items() if not p.exists() or p.read_text(encoding="utf-8") != t]
        for p in bad:
            print(f"matrix.yml 과 다르다: {p.relative_to(ROOT)} — python3 tools/render.py 로 다시 만든다")
        sys.exit(1 if bad else 0)
    for p, t in want.items():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(t, encoding="utf-8")
        print(f"만듦: {p.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
