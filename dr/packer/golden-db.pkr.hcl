# 골든 이미지 — 복구 DB 서버(침해 모드, 3.10 · C-7 · A-12)
# 빌더 둘(AWS AMI · VMware 템플릿)이 같은 설치 절차를 쓴다. 데이터(/var/lib/docker)는 넣지 않는다 —
# 침해 모드에서 감염 전 데이터 디스크를 붙이면 컨테이너 이미지 · 볼륨이 함께 온다(A-11)
packer {
  required_version = ">= 1.16"
  required_plugins {
    amazon = { source = "github.com/hashicorp/amazon", version = "~> 1.8" }
    vmware = { source = "github.com/vmware/vmware", version = "~> 2.1" }
  }
}

variable "region" {
  type    = string
  default = "ap-northeast-2"
}

variable "promote_dir" {
  description = "승격 플레이북 폴더(onprem/infra/files/db-b/root/opt/dr-promote)"
  type        = string
  default     = "../../onprem/infra/files/db-b/root/opt/dr-promote"
}

variable "firstboot_dir" {
  description = "VMware 빌드에만 — 재구축 첫 부팅 장치(netseg/infra 의 files/firstboot/). 빌드 전에 이 자리에 복사한다(저장소에 올리지 않는다)"
  type        = string
  default     = "firstboot"
}

variable "iso_url" {
  description = "Rocky 9.7 minimal ISO — 관리자 PC 에 받아 둔 경로를 주면 빠르다"
  type        = string
  default     = "https://dl.rockylinux.org/vault/rocky/9.7/isos/x86_64/Rocky-9.7-x86_64-minimal.iso"
}

variable "build_password" {
  description = "VMware 빌드 중에만 쓰는 임시 계정 비밀번호 — 빌드 끝에 잠근다"
  type        = string
  sensitive   = true
  default     = ""
}

locals {
  stamp = formatdate("YYYYMMDDhhmm", timestamp())
  name  = "golden-db-rocky97-${local.stamp}"
}

# AWS — Rocky 공식 AMI(9.7) 위에. GitHub Actions(gh-image-build 역할)가 굽는다
source "amazon-ebs" "db" {
  region        = var.region
  instance_type = "t3.small"
  ssh_username  = "rocky"
  ami_name      = local.name
  source_ami_filter {
    filters = {
      name                = "Rocky-9-EC2-Base-9.7-*.x86_64"
      architecture        = "x86_64"
      virtualization-type = "hvm"
      root-device-type    = "ebs"
    }
    owners      = ["792107900819"] # Rocky Enterprise Software Foundation
    most_recent = true
  }
  temporary_security_group_source_public_ip = true
  # Role 태그는 gh-image-build 역할의 지우기 조건이다(bootstrap-dr) — 바꾸면 그쪽도 같이 바꾼다
  tags            = { Role = "golden-db", Project = "cld3-dr", OS = "Rocky 9.7" } # 이미지
  snapshot_tags   = { Role = "golden-db", Project = "cld3-dr", OS = "Rocky 9.7" } # 이미지의 스냅샷
  run_tags        = { Role = "golden-db-build", Project = "cld3-dr" }             # 굽는 동안의 인스턴스 · 키페어 · 보안 그룹
  run_volume_tags = { Role = "golden-db-build", Project = "cld3-dr" }
}

# VMware — 같은 절차로 온프레미스 템플릿. 관리자 PC(VMware Workstation)에서 굽는다
source "vmware-iso" "db" {
  iso_url              = var.iso_url
  iso_checksum         = "sha256:23a1ac1175d8ccada7195863914ef1237f584ff25f73bd53da410d5fffd882b0"
  guest_os_type        = "rockylinux-64"
  # 재구축 도구(netseg/infra tools/rebuild.py)가 이미지 폴더에서 이 이름의 .vmx 를 찾는다 — k3s · base 이미지와 같다
  vm_name              = "Rocky Linux 64-bit"
  # 화면 없이 기동한다 — 원격(SSH) 세션에서 굽으면 화면 모드 기동(vmrun … gui)이 돌아오지 않아 부팅 명령을 입력하지 못했다(2026-10-30)
  headless             = true
  cpus                 = 2
  memory               = 2048
  disk_size            = 20480
  network_adapter_type = "vmxnet3"
  disk_adapter_type    = "nvme"
  output_directory     = "output-vmware/${local.name}"
  # kickstart 를 내주는 임시 HTTP 서버 — 포트를 하나로 고정해 관리자 PC 방화벽에서 그 포트만 VMware NAT 대역에 연다
  http_port_min = 8686
  http_port_max = 8686
  http_content = {
    "/ks.cfg" = templatefile("${path.root}/ks.pkrtpl.hcl", { password = var.build_password })
  }
  boot_command     = ["<up><tab> inst.text inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg<enter>"]
  ssh_username     = "packer"
  ssh_password     = var.build_password
  ssh_timeout      = "40m"
  shutdown_command = "sudo shutdown -P now"
}

build {
  sources = ["source.amazon-ebs.db", "source.vmware-iso.db"]

  # 설치 절차 — 2차 DB편의 db-b 와 같은 것(Docker CE · NFS · Ansible), 9.7 고정
  provisioner "shell" {
    execute_command = "sudo -S sh -eux -c '{{ .Vars }} {{ .Path }}'"
    inline = [
      "echo 9.7 > /etc/dnf/vars/releasever",
      # 온프레미스 서버와 같게 SELinux 끔(RHEL 9 방식 — 커널 인자 selinux=0, 다음 부팅부터)
      "grubby --update-kernel ALL --args selinux=0",
      "sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config",
      "dnf -y install dnf-plugins-core nfs-utils python3 ansible-core",
      "dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo",
      # Docker 저장소에는 9.7 폴더가 없다(9 만) — releasever 고정과 따로 9 로
      "sed -i 's/\\$releasever/9/g' /etc/yum.repos.d/docker-ce.repo",
      "dnf -y install docker-ce docker-ce-cli containerd.io docker-compose-plugin",
      "systemctl enable docker",
      "mkdir -p /opt/stacks",
    ]
  }

  provisioner "shell" {
    only            = ["amazon-ebs.db"]
    execute_command = "sudo -S sh -eux -c '{{ .Vars }} {{ .Path }}'"
    inline = [
      "dnf -y install https://s3.${var.region}.amazonaws.com/amazon-ssm-${var.region}/latest/linux_amd64/amazon-ssm-agent.rpm",
      "systemctl enable amazon-ssm-agent",
    ]
  }

  # 디렉터리 source 끝에 / 가 없으면 /tmp/dr-promote/dr-promote 로 한 겹 더 들어간다 — / 를 붙여 내용만 올린다
  # (내용만 올릴 때는 받는 디렉터리가 미리 있어야 한다 — 접속 계정으로 만든다)
  provisioner "shell" {
    inline = ["rm -rf /tmp/dr-promote && mkdir -p /tmp/dr-promote"]
  }

  provisioner "file" {
    source      = "${var.promote_dir}/"
    destination = "/tmp/dr-promote"
  }

  provisioner "shell" {
    execute_command = "sudo -S sh -eux -c '{{ .Vars }} {{ .Path }}'"
    inline = [
      "rm -rf /opt/dr-promote && mv /tmp/dr-promote /opt/dr-promote && chown -R root:root /opt/dr-promote",
      "dnf clean all",
      "if command -v cloud-init >/dev/null; then cloud-init clean --logs; fi",
    ]
  }

  # VMware — 재구축 첫 부팅 장치(netseg/infra files/firstboot, tools/image-prep.sh 와 같은 결과)
  # 첫 부팅이 guestinfo(open-vm-tools)로 이름 · 주소를 받고 GitHub Infra 의 rebuild.yml 을 ansible-pull(git)로 받는다
  provisioner "shell" {
    only   = ["vmware-iso.db"]
    inline = ["rm -rf /tmp/firstboot && mkdir -p /tmp/firstboot"]
  }

  provisioner "file" {
    only        = ["vmware-iso.db"]
    source      = "${var.firstboot_dir}/"
    destination = "/tmp/firstboot"
  }

  provisioner "shell" {
    only            = ["vmware-iso.db"]
    execute_command = "sudo -S sh -eux -c '{{ .Vars }} {{ .Path }}'"
    inline = [
      "dnf -y install open-vm-tools git",
      "systemctl enable vmtoolsd",
      "install -m 0755 /tmp/firstboot/netseg-firstboot.sh /usr/local/sbin/netseg-firstboot.sh",
      "install -m 0644 /tmp/firstboot/netseg-firstboot.service /etc/systemd/system/netseg-firstboot.service",
      "systemctl enable netseg-firstboot.service",
      "rm -rf /tmp/firstboot",
      "dnf clean all",
    ]
  }

  # VMware 빌드 계정은 끝에 잠근다(템플릿에 쓸 수 있는 비밀번호가 남지 않게)
  # 복제할 VM 마다 새로 만들어지게 machine-id 를 비우고 SSH 호스트 키를 지운다(image-prep.sh 와 같다)
  provisioner "shell" {
    only            = ["vmware-iso.db"]
    execute_command = "sudo -S sh -eux -c '{{ .Vars }} {{ .Path }}'"
    inline          = ["passwd -l packer", "truncate -s 0 /etc/machine-id", "rm -f /etc/ssh/ssh_host_*"]
  }
}
