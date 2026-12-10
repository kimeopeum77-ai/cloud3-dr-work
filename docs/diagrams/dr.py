"""재해 복구 구성도 — docs/images/dr-architecture.png 를 만든다.

다시 그리기(Graphviz 필요):
    pip install diagrams==0.25.1
    python docs/diagrams/dr.py
계정 번호 · 공인 IP · 자원 ID 는 그림에 넣지 않는다.
"""
import os
from html import escape

from diagrams import Cluster, Diagram, Edge
from diagrams.aws.compute import ECR, EKS, EC2
from diagrams.aws.network import ALB, Route53
from diagrams.aws.security import Guardduty, KMS
from diagrams.aws.storage import S3, CloudendureDisasterRecovery as DRS
from diagrams.aws.management import Cloudtrail

from diagrams.k8s.compute import Pod
from diagrams.onprem.compute import Server
from diagrams.onprem.gitops import Argocd
from diagrams.onprem.vcs import Github

FONT = "Malgun Gothic Bold"
INK = "#111111"
IMAGES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "images")

# GitHub README 는 그림을 폭 900px 안팎으로 줄여 보여 준다. 줄어든 뒤에도 읽히게 글자를 크고 굵고 진하게 둔다.
# 선의 글자 크기는 diagrams 가 선마다 13pt 로 덮어쓰므로 기본값을 여기서 바꾼다.
Edge._default_edge_attrs = {**Edge._default_edge_attrs, "fontname": FONT, "fontsize": "26", "fontcolor": INK}

graph_attr = {"fontname": FONT, "fontsize": "34", "fontcolor": INK, "pad": "0.3", "nodesep": "0.35",
              "ranksep": "1.2", "splines": "spline"}
node_attr = {"fontname": FONT, "fontsize": "28", "fontcolor": INK}
edge_attr = {"penwidth": "2"}
CLUSTER = {"fontname": FONT, "fontsize": "28", "fontcolor": INK, "labeljust": "l"}


def icon(cls, text):
    """아이콘과 이름을 HTML 표 하나로 묶은 노드.

    diagrams 기본 노드는 크기가 아이콘 폭(1.4in)에 고정돼 있어 긴 이름이 상자 밖으로 나간다.
    표로 묶으면 Graphviz 가 이름까지 포함한 크기로 자리를 잡아 묶음 상자 안에 들어간다."""
    src = cls._load_icon(cls).replace("\\", "/")
    lines = "<BR/>".join(escape(line) for line in text.split("\n"))
    label = (f'<<TABLE BORDER="0" CELLSPACING="6" CELLPADDING="0">'
             f'<TR><TD FIXEDSIZE="TRUE" WIDTH="96" HEIGHT="96"><IMG SRC="{src}" SCALE="TRUE"/></TD></TR>'
             f'<TR><TD>{lines}</TD></TR></TABLE>>')
    return cls(label, shape="plaintext", image="", fixedsize="false", width="0", height="0")


with Diagram("NUBE IT 재해 복구 — 온프레미스에서 AWS 로", filename=os.path.join(IMAGES, "dr-architecture"),
             outformat="png", show=False, direction="TB", graph_attr=graph_attr, node_attr=node_attr,
             edge_attr=edge_attr):
    with Cluster("온프레미스", graph_attr=CLUSTER):
        db = icon(Server, "DB 서버 db-b\nDRS 에이전트 · 덤프")
        gh = icon(Github, "GitHub\nActions · GitOps 사본")

    with Cluster("AWS 백업 · 감사 계정 (backup)", graph_attr=CLUSTER):
        dump = icon(S3, "덤프 버킷\nObject Lock 30일")
        trail = icon(Cloudtrail, "감사 버킷\nCloudTrail")
        gd_bk = icon(Guardduty, "GuardDuty")

    with Cluster("AWS DR 전용 계정", graph_attr=CLUSTER):
        with Cluster("늘 켜 둠 (bootstrap-dr · dr-base)", graph_attr=CLUSTER):
            drs = icon(DRS, "DRS 복제\n스테이징 VPC")
            kms = icon(KMS, "KMS 키")
            ecr = icon(ECR, "ECR")
            zone = icon(Route53, "공개 영역\nnube.it.kr")

        with Cluster("재해 · 훈련 때만 세움 (site · site-apps)", graph_attr=CLUSTER):
            alb = icon(ALB, "ALB\n(WAF 선택)")
            with Cluster("복구 VPC 10.80.0.0/16", graph_attr=CLUSTER):
                eks = icon(EKS, "EKS Auto Mode")
                argo = icon(Argocd, "Argo CD\nKyverno")
                apps = icon(Pod, "DR 앱 5개\nKeycloak · 점검 웹\nGLPI · NetBox · Mattermost")
                rdb = icon(EC2, "복구 DB 서버\n(DRS 기동)")

    # README 에서 줄어들어도 읽히게 폭을 줄인다 — 온프레미스 · 백업 계정을 맨 위 한 줄에 두고(constraint=false),
    # DR 계정은 늘 켜 둠 → 재해 때 세움 순서로 아래로 쌓는다(보이지 않는 선 invis)
    db >> Edge(label="블록 복제", color="darkgreen") >> drs
    db >> Edge(label="암호화 덤프", color="darkgreen", constraint="false") >> dump
    kms >> Edge(style="dotted", constraint="false") >> drs
    for top in (drs, kms, ecr):
        top >> Edge(style="invis") >> alb
    zone >> Edge(label="전환 때 이름", style="dashed") >> alb
    for node in (eks, argo):
        alb >> Edge(style="invis") >> node
    alb >> Edge(label="HTTPS", color="darkgreen") >> apps
    apps >> Edge(label="DB", color="darkgreen") >> rdb
    drs >> Edge(label="재해 때 기동", color="darkgreen", style="dashed") >> rdb
    gh >> Edge(label="Terraform (OIDC)", color="purple") >> eks
    argo >> Edge(label="정의 받기", color="purple", style="dashed", constraint="false") >> gh
    argo >> Edge(label="이미지", constraint="false") >> ecr
