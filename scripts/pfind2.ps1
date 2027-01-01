# Top-bin search: 1980, 1995, 1965 with monotonic bounds. Writes pfind2-summary.log, pfind2-vmin.csv
$Cfg = . "$PSScriptRoot\config.ps1"
$root=$Cfg.Work; $sum="$root\pfind2-summary.log"; $csv="$root\pfind2-vmin.csv"
function Lg($m){ Add-Content $sum "$(Get-Date -f HH:mm:ss) $m" }
$script:cnt=100
function Health { Start-Sleep 20; $q = nvidia-smi '--query-gpu=name' '--format=csv,noheader' 2>&1 | Out-String; if ($q -notmatch 'GTX') { return $false }; $s = & $Cfg.Ssdiag 2>&1 | Out-String; return ($s -match '= 16/16 SM') }
function PT($T,$V,$secs,$mix) { $script:cnt++; $tag="h$T-v$($V.ToString().Replace('.','p'))-$mix-$($script:cnt)"
  & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\ptest.ps1" -T $T -Vc $V -Secs $secs -Mix $mix -Mem 900 -Tag $tag | Out-Null
  $r = Get-Content "$root\pt\$tag\result.json" -Raw -EA SilentlyContinue | ConvertFrom-Json
  if (-not $r) { Lg "  $T@$V $mix NO RESULT"; return 'ERROR' }
  Lg ("  {0}@{1} {2} {3}s -> {4} flips={5} crash={6} {7}W {8}C top {9}" -f $T,$V,$mix,$secs,$r.verdict,$r.flips,$r.crash,$r.wAvg,$r.tmax,($r.top -join ' '))
  if ($r.crash -or $r.hung -or $r.events -gt 0 -or $r.verdict -eq 'ERROR') { if (-not (Health)) { Lg 'ABORT: GPU unhealthy'; Add-Content $sum STOPPED; exit 1 } }
  return $r.verdict }
function Grid($v){ [math]::Round($v/6.25)*6.25 }
Set-Content $csv 'T,Vmin,status'
$floor=962.5; $ceil=1043.75; $start=@{1980=1006.25;1995=1031.25;1965=987.5}; $res=@{}
foreach ($T in 1980,1995,1965) {
  $fl = $floor; $ce = $ceil
  foreach ($k in $res.Keys) { if ($k -lt $T) { $fl=[math]::Max($fl,$res[$k]) } else { $ce=[math]::Min($ce,$res[$k]) } }
  $v = [math]::Min([math]::Max($start[$T],$fl),$ce); Lg "--- T=$T floor=$fl ceil=$ce start=$v"
  $r = PT $T $v 180 'fast'; $lo=$null; $hi=$null
  if ($r -eq 'PASS') { $hi=$v; $c=Grid ($v-12.5); while ($c -ge $fl) { if ((PT $T $c 180 'fast') -eq 'PASS') { $hi=$c; $c=Grid ($c-12.5) } else { $lo=$c; break } }; if ($null -eq $lo) { $lo = $fl - 6.25 } }
  else { $lo=$v; $c=Grid ($v+12.5); while ($c -lt $ce) { if ((PT $T $c 180 'fast') -eq 'PASS') { $hi=$c; break } else { $lo=$c; $c=Grid ($c+12.5) } }; if ($null -eq $hi) { $hi=$ce } }
  while (($hi-$lo) -gt 6.26) { $mid=Grid (($lo+$hi)/2); if ($mid -le $lo -or $mid -ge $hi) { break }; if ((PT $T $mid 180 'fast') -eq 'PASS') { $hi=$mid } else { $lo=$mid } }
  $vmin=[math]::Max($hi,$fl); $ok=$false
  for ($k=0;$k -lt 3;$k++) { $a=PT $T $vmin 360 'fast'; $b=if($a -eq 'PASS'){PT $T $vmin 300 'std'}else{'FAIL'}; if ($a -eq 'PASS' -and $b -eq 'PASS'){$ok=$true;break} else { $vmin+=6.25; Lg "  confirm failed -> V=$vmin" } }
  $st=if($ok){'CONFIRMED'}else{'UNCONFIRMED'}; $res[$T]=$vmin; Lg "RESULT T=$T Vmin=$vmin $st"; Add-Content $csv "$T,$vmin,$st"
}
Lg '=== pfind2 done ==='; Add-Content $sum DONE
