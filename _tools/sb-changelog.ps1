<#
  sb-changelog.ps1 - _backup 폴더 기반 롤백 도구 (2026-12-09 새 PC에서 재작성)

  각 프로젝트 폴더의 _backup\<파일명>__<yyyyMMdd-HHmmss>_before.<확장자> 를
  변경ID CHG-<yyyyMMdd-HHmmss> 로 인식한다.

  사용법
    & 'C:\프로젝트_박정식\_tools\sb-changelog.ps1' -Begin -File <대상>          # 수정 전 백업 → 변경ID 출력
    & 'C:\프로젝트_박정식\_tools\sb-changelog.ps1' -List                      # 롤백 가능한 변경 목록
    & 'C:\프로젝트_박정식\_tools\sb-changelog.ps1' -Rollback CHG-20261202-134606 # 해당 변경 직전 상태로 복원
    & 'C:\프로젝트_박정식\_tools\sb-changelog.ps1' -Rollback CHG-... -WhatIf     # 실제 복원 없이 확인만
    & 'C:\프로젝트_박정식\_tools\sb-changelog.ps1' -Menu                         # 번호 선택 메뉴 (변경이력_롤백.cmd)

  롤백 전 현재 파일은 같은 _backup 폴더에 새 시각으로 백업되므로, 출력되는 변경ID로 롤백을 되돌릴 수 있다.
#>
param(
  [switch]$Begin,
  [string]$File,
  [string]$Rollback,
  [switch]$List,
  [switch]$Menu,
  [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Pattern = '^(?<name>.+)__(?<stamp>\d{8}-\d{6})_before$'

function Get-Backups {
  Get-ChildItem -LiteralPath $Root -Recurse -Directory -Filter '_backup' |
    Where-Object { $_.FullName -notmatch '\\\.git\\' } |
    ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -File } |
    ForEach-Object {
      if ($_.BaseName -match $Pattern) {
        $proj = $_.Directory.Parent
        [pscustomobject]@{
          Id      = 'CHG-' + $Matches.stamp
          Project = $proj.Name
          File    = $Matches.name + $_.Extension
          Target  = Join-Path $proj.FullName ($Matches.name + $_.Extension)
          Backup  = $_.FullName
        }
      }
    } | Sort-Object Id -Descending
}

function Show-Backups($items) {
  if (-not $items) { Write-Host '롤백 가능한 백업이 없습니다.'; return }
  $i = 1
  foreach ($b in $items) {
    '{0,3}. {1}  {2}  /  {3}' -f $i, $b.Id, $b.Project, $b.File | Write-Host
    $i++
  }
}

function Invoke-Rollback([string]$Id) {
  if ($Id -notmatch '^CHG-') { $Id = 'CHG-' + $Id }
  $all = @(Get-Backups)
  $hits = @($all | Where-Object { $_.Id -eq $Id })
  if ($hits.Count -eq 0) {
    Write-Host "[$Id] 에 해당하는 백업 파일이 없습니다. 롤백 가능한 목록:" -ForegroundColor Yellow
    Show-Backups $all
    return
  }
  foreach ($b in $hits) {
    Write-Host "[$Id] $($b.Project) / $($b.File)"
    Write-Host "  복원 원본: $($b.Backup)"
    if ($WhatIf) { Write-Host '  (WhatIf) 실제 복원하지 않음'; continue }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    if (Test-Path -LiteralPath $b.Target) {
      $base = [IO.Path]::GetFileNameWithoutExtension($b.Target)
      $ext  = [IO.Path]::GetExtension($b.Target)
      $pre  = Join-Path (Split-Path -Parent $b.Backup) ("{0}__{1}_before{2}" -f $base, $stamp, $ext)
      Copy-Item -LiteralPath $b.Target -Destination $pre
      Write-Host "  현재 파일 백업: $pre"
      Write-Host "  이 롤백을 되돌리려면: -Rollback CHG-$stamp" -ForegroundColor Cyan
    }
    Copy-Item -LiteralPath $b.Backup -Destination $b.Target -Force
    Write-Host '  복원 완료' -ForegroundColor Green
  }
  Write-Host '※ _변경로그.md 에 롤백 기록을 남기세요. 배포하려면 해당 파일만 git add 후 commit/push.'
}

if ($Begin) {
  if (-not $File) { Write-Host '-Begin 에는 -File <대상 파일> 이 필요합니다.' -ForegroundColor Yellow; return }
  $src = (Resolve-Path -LiteralPath $File).Path
  $dir = Join-Path (Split-Path -Parent $src) '_backup'
  New-Item -ItemType Directory -Force $dir | Out-Null
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $dst = Join-Path $dir ("{0}__{1}_before{2}" -f [IO.Path]::GetFileNameWithoutExtension($src), $stamp, [IO.Path]::GetExtension($src))
  Copy-Item -LiteralPath $src -Destination $dst
  Write-Host "변경ID: CHG-$stamp"
  Write-Host "백업: $dst"
  return
}

if ($Rollback) { Invoke-Rollback $Rollback; return }

if ($Menu) {
  $items = @(Get-Backups | Select-Object -First 30)
  Write-Host "=== 변경이력 롤백 ($Root) ===`n"
  Show-Backups $items
  if (-not $items) { return }
  $sel = Read-Host "`n롤백할 번호 (엔터=취소)"
  if (-not $sel) { Write-Host '취소했습니다.'; return }
  $n = 0
  if (-not [int]::TryParse($sel, [ref]$n) -or $n -lt 1 -or $n -gt $items.Count) { Write-Host '잘못된 번호입니다.'; return }
  $pick = $items[$n - 1]
  $ok = Read-Host "$($pick.Id) $($pick.Project)/$($pick.File) 를 이 변경 직전 상태로 복원할까요? (y/N)"
  if ($ok -ne 'y') { Write-Host '취소했습니다.'; return }
  Invoke-Rollback $pick.Id
  return
}

# 기본: 목록
Show-Backups @(Get-Backups)
