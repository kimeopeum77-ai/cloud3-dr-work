# 저장소 밖에 복사해 쓴다(값만 바꾼다). 계정 번호는 넣지 않는다 — 프로필이 계정을 정한다
profile     = "dr"
alert_email = "nubeit@googlegroups.com" # 팀 Google 그룹(외부 게시 허용) — SNS 확인 메일은 한 사람만 확인
# account_id = "<DR 계정 12자리>" # 넣으면 다른 계정에는 적용을 거부한다(선택)
people              = ["sdy", "psh", "ksw", "lsh"] # 팀원 — 읽기 전용, MFA 필수(손두영 · 박승훈 · 강성원 · 임성환). 관리자는 계정 소유자
people_pgp_key_file = "people.pgp.b64"             # 임시 비밀번호 암호화 공개키(개인키는 계정 소유자 PC 의 gpg)
