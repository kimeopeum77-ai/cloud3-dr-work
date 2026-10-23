# 프로젝트 종료 예약(sunset.tf) — EventBridge Scheduler 가 부른다
#   mode=notice : 며칠 전 미리 알림만
#   mode=sunset : DRS 원본 서버를 모두 끊고 지운다(복제 서버 · 스테이징 디스크가 사라져 비용이 멈춘다) → 전체 삭제를 알린다
import os

import boto3

drs = boto3.client("drs")
sns = boto3.client("sns")


def _servers():
    out = []
    for page in drs.get_paginator("describe_source_servers").paginate(filters={}):
        out += page["items"]
    return out


def _name(s):
    return s.get("sourceProperties", {}).get("identificationHints", {}).get("hostname") or s["sourceServerID"]


def handler(event, _context):
    mode = (event or {}).get("mode", "sunset")
    at = os.environ["SUNSET_AT"]
    servers = _servers()
    lines = []
    if mode == "sunset":
        for s in servers:
            sid = s["sourceServerID"]
            try:
                drs.disconnect_source_server(sourceServerID=sid)
                lines.append(f"- {_name(s)} ({sid}): 연결 끊음")
                drs.delete_source_server(sourceServerID=sid)
                lines.append(f"- {_name(s)}: 원본 서버 삭제")
            except Exception as e:  # 한 대가 실패해도 나머지는 계속, 메일에 남긴다
                lines.append(f"- {_name(s)} ({sid}): 실패 — {e}")
        subject = "[DR] 프로젝트 종료 — DRS 복제를 끊었다. 전체 삭제를 실행할 것"
        body = [f"예약 시각({at} KST)이 되어 DRS 복제를 끊었다.", ""] + (lines or ["- 원본 서버 없음"]) + [
            "", "남은 일(계정 주인, 관리자 PC): dr/teardown.sh 로 지울 목록 확인 → dr/teardown.sh --yes"]
    else:
        subject = f"[DR] 프로젝트 종료 예정 — {at} KST 에 DRS 복제가 끊긴다"
        body = [f"{at} KST 에 DRS 복제를 자동으로 끊는다(원본 서버 {len(servers)}대).",
                "미루려면 dr-base 의 sunset_at 을 바꿔 다시 적용한다.",
                "그 뒤 전체 삭제는 계정 주인이 dr/teardown.sh --yes 로 한다."]
    sns.publish(TopicArn=os.environ["TOPIC_ARN"], Subject=subject[:100], Message="\n".join(body))
    return {"mode": mode, "servers": len(servers), "result": lines}
