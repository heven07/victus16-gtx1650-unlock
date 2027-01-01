# Find minimum passing voltage per frequency (zero margin) using ptest.ps1. Results: pfind-summary.log, pfind-vmin.csv
param([string]$Targets = "2070;2010;1950;1890;1830;1770;1710;1650;1590;1530;1440;1350;1260;1170;1080", [int]$FastSecs = 180)
$Cfg = . "$PSScriptRoot\config.ps1"
$root=$Cfg.Work; $sum="$root\pfind-summary.log"; $csv="$root\pfind-vmin.csv"; $nv=$Cfg.Nvoc
function Lg($m) { Add-Content $sum "$(Get-Date -f HH:mm:ss) $m"; }
$m0 = Import-Csv "$root\curve-abs-m0.csv"; $n30 = Import-Csv "$root\no150-curve.csv"   # n30 = FACTORY table (proven clean); neg30 is NOT clean
function FirstV($tbl,$T) { $r = $tbl | ? { [int64]$_.frequency -ge ($T*1000) } | select -First 1; if ($r) { [double]$r.voltage/1000 } else { $null } }
$script:cnt = 0
function Health { Start-Sleep 20; $q = nvidia-smi '--query-gpu=name' '--format=csv,noheader' 2>&1 | Out-String; if ($q -notmatch 'GTX') { return $false }; $s = & $Cfg.Ssdiag 2>&1 | Out-String; return ($s -match '= 16/16 SM') }
function PT($T,$V,$secs,$mix) { $script:cnt++; $tag = "t$T-v$($V.ToString().Replace('.','p'))-$mix-$($script:cnt)"
  & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\ptest.ps1" -T $T -Vc $V -Secs $secs -Mix $mix -Mem 900 -Tag $tag | Out-Null
  $r = Get-Content "$root\pt\$tag\result.json" -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json
  if (-not $r) { Lg "  $T@$V $mix : NO RESULT"; return 'ERROR' }
  Lg ("  {0}@{1} {2} {3}s -> {4} flips={5} crash={6} ev={7} | {8} W {9} C clkMin {10} | top {11}" -f $T,$V,$mix,$secs,$r.verdict,$r.flips,$r.crash,$r.events,$r.wAvg,$r.tmax,$r.clkMin,($r.top -join ' '))
  if ($r.crash -or $r.hung -or $r.events -gt 0 -or $r.verdict -eq 'ERROR') { if (-not (Health)) { Lg 'ABORT: GPU unhealthy or not 16 SM after failure'; Add-Content $sum 'STOPPED'; exit 1 } }
  return $r.verdict }
function Grid($v) { [math]::Round($v/6.25)*6.25 }
while (-not (Test-Path "$root\p7-done.log")) { Start-Sleep 15 }
Lg "=== pfind start; fast=$FastSecs s ==="
# controls
$c1 = PT 1905 1043.75 $FastSecs 'fast'; Lg "NEG CONTROL (factory curve, fast): $c1 (must PASS)"; if ($c1 -ne 'PASS') { Lg 'Control failed -> detector/baseline problem. STOP.'; Add-Content $sum 'STOPPED'; exit 2 }
Set-Content $csv 'T,Vmin,status'
foreach ($T in ($Targets.Split(';') | % { [int]$_ })) {
  $v0 = FirstV $m0 $T; $vn = FirstV $n30 $T; Lg "--- T=$T  tuner(m0) V=$v0  factory V=$vn"
  $status = ''; $vmin = $null
  $r0 = PT $T $v0 $FastSecs 'fast'
  if ($r0 -eq 'PASS') { $vmin = $v0 }
  else {
    $lo = $v0; $hi = $null
    if ($vn) { $hi = $vn; $rh = PT $T $hi $FastSecs 'fast'; if ($rh -ne 'PASS') { Lg "  factory voltage also fails -> climbing"; $hi = $null; $lo = $vn } }
    if (-not $hi) { $c = Grid ($lo + 12.5); while ($c -le 1050) { $rc = PT $T $c $FastSecs 'fast'; if ($rc -eq 'PASS') { $hi = $c; break } else { $lo = $c }; $c = Grid ($c + 12.5) } }
    if (-not $hi) { $status = 'UNSTABLE<=1050'; Lg "  T=$T UNSTABLE up to 1050 mV" }
    else { while (($hi - $lo) -gt 6.26) { $mid = Grid (($lo + $hi)/2); if ($mid -le $lo -or $mid -ge $hi) { break }; $rm = PT $T $mid $FastSecs 'fast'; if ($rm -eq 'PASS') { $hi = $mid } else { $lo = $mid } }; $vmin = $hi }
  }
  if ($vmin) {   # confirmation: longer fast + standard mix; bump 6.25 on failure (max 2)
    $ok = $false; for ($k=0; $k -lt 3; $k++) { $a = PT $T $vmin 360 'fast'; $b = if ($a -eq 'PASS') { PT $T $vmin 300 'std' } else { 'FAIL' }; if ($a -eq 'PASS' -and $b -eq 'PASS') { $ok = $true; break } else { $vmin = $vmin + 6.25; Lg "  confirm failed -> V=$vmin" } }
    $status = if ($ok) { 'CONFIRMED' } else { 'UNCONFIRMED' }
  }
  Lg "RESULT T=$T Vmin=$vmin $status"; Add-Content $csv "$T,$vmin,$status"
}
Lg '=== pfind done ==='; Add-Content $sum 'DONE'

