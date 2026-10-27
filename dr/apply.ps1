# 사람이 적용하는 루트(bootstrap-dr · dr-base · backup)를 관리자 PC 에서 적용한다 — dr/terraform/README.md "바꿔 적용할 때"
#   .\dr\apply.ps1 dr-base                 # main 의 dr-plan 이 만든 plan 파일을 받아 그대로 적용
#   .\dr\apply.ps1 backup                  # backup 은 GitHub 가 닿지 않으므로(D3) 이 PC 에서 plan 한 뒤 적용
#   .\dr\apply.ps1 dr-base -AllowDestroy   # plan 에 삭제 · 교체가 있어도 진행(의도한 경우만)
# 변수는 저장소 변수(gh variable)가 원본이다 — PC 의 dr-tfvars 파일은 쓰지 않는다
param(
  [Parameter(Mandatory = $true, Position = 0)][ValidateSet('bootstrap-dr', 'dr-base', 'backup')][string]$Root,
  [switch]$AllowDestroy
)
$ErrorActionPreference = 'Stop'
$Repo = 'kimeopeum77-ai/cloud3-dr-work'
# terraform · gh 의 출력(UTF-8)을 그대로 읽는다 — 콘솔 기본(한국어 Windows 는 CP949)으로 읽으면 한글 설명이 깨져 JSON 해석이 실패한다
$prevEnc = [Console]::OutputEncoding
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)

function Check($what) { if ($LASTEXITCODE -ne 0) { throw "$what 실패(종료 코드 $LASTEXITCODE)" } }
foreach ($c in 'git', 'gh', 'aws', 'terraform') {
  if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { throw "$c 이(가) PATH 에 없습니다" }
}

# 로그인 — 만료되었으면 aws login, 그리고 그 프로필이 정해진 계정인지 확인한다
# (2026-10-27 bk 를 다시 로그인할 때 DR 계정으로 들어가 backup plan 이 DR 자격으로 돌았다)
function Login($p, $varName) {
  $want = (gh variable get $varName -R $Repo); Check "gh variable get $varName"
  $got = aws sts get-caller-identity --profile $p --query Account --output text 2> $null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "$p 프로필 로그인 — 브라우저에서 계정 $want 으로 로그인합니다"
    aws login --profile $p; Check "aws login --profile $p"
    $got = aws sts get-caller-identity --profile $p --query Account --output text; Check 'aws sts get-caller-identity'
  }
  if ("$got".Trim() -ne "$want".Trim()) {
    throw "$p 프로필이 계정 $got 에 로그인되어 있습니다(필요: $want) — aws logout --profile $p 뒤 aws login --profile $p 로 계정 $want 에 다시 로그인합니다"
  }
}
Login 'dr' 'DR_ACCOUNT_ID'                               # state 버킷은 DR 전용 계정에 있다(세 루트 모두)
if ($Root -eq 'backup') { Login 'bk' 'BK_ACCOUNT_ID' }   # backup 의 자원은 백업 · 감사 계정
$env:AWS_PROFILE = 'dr'                  # 백엔드와 bootstrap-dr · dr-base 공급자가 이 프로필을 쓴다(plan 에는 프로필이 없다)

$top = (git -C $PSScriptRoot rev-parse --show-toplevel); Check 'git rev-parse'
git -C $top fetch -q origin main; Check 'git fetch'
if ((git -C $top rev-parse HEAD) -ne (git -C $top rev-parse origin/main)) {
  Write-Warning '작업 사본이 origin/main 과 다릅니다. 적용 내용은 plan 이 정하지만, git pull 로 맞춰 두기를 권합니다'
}

$work = Join-Path ([IO.Path]::GetTempPath()) ("dr-apply-$Root-" + (Get-Date -Format 'yyyyMMddHHmmss'))
New-Item -ItemType Directory -Path $work | Out-Null
$plan = Join-Path $work 'tfplan'
Push-Location (Join-Path $top "dr/terraform/$Root")
try {
  terraform init -input=false | Out-Null; Check 'terraform init'

  if ($Root -ne 'backup') {
    # main 의 마지막 dr-plan 성공 실행 — 그 뒤로 이 루트가 바뀌었으면 쓰지 않는다
    $run = gh run list -R $Repo -w dr-plan -b main --status success -L 1 --json databaseId,headSha | ConvertFrom-Json
    Check 'gh run list'
    if (-not $run) { throw 'main 의 dr-plan 성공 실행이 없습니다 — gh workflow run dr-plan -R ' + $Repo + ' --ref main' }
    $run = @($run)[0]
    git -C $top diff --quiet $run.headSha origin/main -- "dr/terraform/$Root"
    if ($LASTEXITCODE -ne 0) { throw "plan($($run.headSha.Substring(0, 7))) 뒤에 main 의 $Root 가 바뀌었습니다 — 새 dr-plan 실행이 끝난 뒤 다시 실행합니다" }
    gh run download $run.databaseId -R $Repo -n "plan-$Root" -D $work
    if ($LASTEXITCODE -ne 0) { throw 'plan 파일을 받지 못했습니다(하루 보관) — gh workflow run dr-plan -R ' + $Repo + ' --ref main 으로 다시 만듭니다' }
    Write-Host "plan: dr-plan 실행 $($run.databaseId) · 커밋 $($run.headSha.Substring(0, 7))"
    # Lambda 압축 파일 — plan 에는 경로만 있으므로 CI 가 plan 할 때 만든 파일로 바꿔 둔다(PC 의 옛 파일이 올라가지 않게)
    $build = Join-Path $work '.build'
    if (Test-Path $build) {
      New-Item -ItemType Directory -Force -Path '.build' | Out-Null
      Copy-Item -Force -Path (Join-Path $build '*') -Destination '.build'
    }
  }
  else {
    # backup — 저장소 변수로 이 PC 에서 plan
    $v = @{}
    foreach ($n in 'DR_ACCOUNT_ID', 'ALERT_EMAIL', 'BK_LOCK_MODE', 'BK_RESTORE_READ_ENABLED', 'ONPREM_CA_CERT') {
      $v[$n] = (gh variable get $n -R $Repo) -join "`n"; Check "gh variable get $n"
    }
    $ca = Join-Path $work 'ca.crt'
    [IO.File]::WriteAllText($ca, ($v.ONPREM_CA_CERT -replace "`r`n", "`n").TrimEnd() + "`n")
    $bk = (gh variable get BK_ACCOUNT_ID -R $Repo); Check 'gh variable get BK_ACCOUNT_ID'
    terraform plan -input=false -out="$plan" `
      "-var=profile=bk" "-var=account_id=$bk" "-var=dr_account_id=$($v.DR_ACCOUNT_ID)" "-var=alert_email=$($v.ALERT_EMAIL)" `
      "-var=lock_mode=$($v.BK_LOCK_MODE)" "-var=restore_read_enabled=$($v.BK_RESTORE_READ_ENABLED)" "-var=ca_cert_file=$ca" | Out-Null
    Check 'terraform plan'
  }

  # 저장된 plan 은 만든 Terraform 과 같은 판에서만 적용된다
  $j = terraform show -json "$plan" | ConvertFrom-Json; Check 'terraform show'
  $mine = (terraform version -json | ConvertFrom-Json).terraform_version
  if ($j.terraform_version -ne $mine) { throw "plan 은 Terraform $($j.terraform_version), 이 PC 는 $mine — 같은 판을 설치합니다" }

  $changes = @($j.resource_changes | Where-Object { ($_.change.actions -join ',') -notin @('no-op', 'read') })
  if ($changes.Count -eq 0) { Write-Host '바꿀 것이 없습니다.'; return }
  $kind = { param($a) switch ($a -join ',') { 'create' { '추가' } 'update' { '변경' } 'delete' { '삭제' } default { '교체' } } }
  Write-Host ''
  foreach ($c in $changes) { Write-Host ("  {0}  {1}" -f (& $kind $c.change.actions), $c.address) }
  $byKind = $changes | Group-Object { & $kind $_.change.actions } | ForEach-Object { "$($_.Name) $($_.Count)" }
  Write-Host ("`n합계: " + ($byKind -join ' · '))

  $risky = @($changes | Where-Object { $_.change.actions -contains 'delete' })
  if ($risky.Count -gt 0 -and -not $AllowDestroy) {
    throw "삭제 · 교체가 $($risky.Count)건 있습니다 — 원인을 먼저 확인합니다. 의도한 것이면 -AllowDestroy 를 붙입니다"
  }
  if ((Read-Host "`n$Root 에 적용하려면 yes") -ne 'yes') { Write-Host '적용하지 않았습니다.'; return }
  terraform apply -input=false "$plan"; Check 'terraform apply'
}
finally {
  Pop-Location
  [Console]::OutputEncoding = $prevEnc
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
