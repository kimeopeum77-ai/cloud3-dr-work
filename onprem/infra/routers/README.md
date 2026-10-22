# 라우터 정책(3차) — Gitea `netseg/infra` 의 사본

원본은 Gitea `netseg/infra`(라우터가 pull 하는 저장소)다. 여기서 고치지 않는다 — Gitea 에서 고치고 이 사본을 맞춘다.

| 파일 | 내용 |
|---|---|
| `matrix.yml` | 통신목록 원본 |
| `tools/render.py` | `matrix.yml` → `files/netseg-common.nft` (`--check` 는 같은지만 본다) |
| `files/netseg-common.nft` | 생성된 공통 파일 |
| `routers/rt-dmz.nft` | rt-dmz 로컬 파일(71 의 1500 masquerade 포함) |
