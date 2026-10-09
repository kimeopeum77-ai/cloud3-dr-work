# Rocky 9.7 kickstart — Packer 가 빌드 때만 내준다(http_content)
text
lang en_US.UTF-8
keyboard us
timezone Asia/Seoul --utc
network --bootproto=dhcp --activate
rootpw --lock
user --name=packer --groups=wheel --password=${password} --plaintext
firewall --enabled --ssh
# 온프레미스 서버는 모두 SELinux 를 끈다 — 같게
selinux --disabled
bootloader --location=mbr
zerombr
clearpart --all --initlabel
autopart --type=lvm
skipx
reboot
%packages --ignoremissing
@^minimal-environment
sudo
openssh-server
%end
%post
echo 'packer ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/packer
chmod 0440 /etc/sudoers.d/packer
%end
