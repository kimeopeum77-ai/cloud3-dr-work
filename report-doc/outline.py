# -*- coding: utf-8 -*-
"""책갈피 정리 — 조판용 WORD JOINER(U+2060)를 걷어 낸다.

어절 묶음 단계가 본문 한글 사이에 U+2060 을 넣는다. WeasyPrint 는 제목 글자를
그대로 책갈피로 쓰므로 이 문자가 책갈피에 남고, 뷰어에 따라 빈 칸으로 그려
`개 요` 처럼 보인다. PDF 를 쓴 직후에 부른다.

    import outline
    outline.clean(pdf_path)
"""
WJ = "⁠"


def clean(pdf_path):
    import pypdf
    from pypdf.generic import NameObject, TextStringObject
    w = pypdf.PdfWriter(clone_from=str(pdf_path))
    root = w._root_object.get("/Outlines")
    n = 0

    def walk(ref):
        nonlocal n
        while ref is not None:
            o = ref.get_object()
            t = str(o.get("/Title", ""))
            if WJ in t:
                o[NameObject("/Title")] = TextStringObject(t.replace(WJ, ""))
                n += 1
            if "/First" in o:
                walk(o["/First"])
            ref = o.get("/Next")

    if root is not None and "/First" in root.get_object():
        walk(root.get_object()["/First"])
        w.write(str(pdf_path))
    return n
