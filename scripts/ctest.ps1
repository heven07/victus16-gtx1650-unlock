# Single-point flat-top test. Usage: ptest.ps1 -T 2070 -Vc 1037.5 -Secs 180 -Mix fast|std -Mem 900 -Tag name
param([string]$Curve, [int]$Secs = 300, [string]$Mix = 'fast', [int]$Mem = 900, [string]$Tag = 'ct', [int]$NoReset = 0, [int]$Pin = 0)
$Cfg = . "$PSScriptRoot\config.ps1"
$root=$Cfg.Work; $nv=$Cfg.Nvoc; $cli="$nv\nvoc-cli-v0.3.1-alpha.1-windows-amd64.exe"; $stress="$nv\cli-stressor-cuda-rs-v0.3.1-alpha.1-windows-amd64.exe"; $ss=$Cfg.Ssdiag
$out="$root\pt\$Tag"; New-Item -ItemType Directory $out -Force | Out-Null
$base = Import-Csv "$root\no150-curve.csv"; $lowc = Import-Csv "$root\$Low"
& $cli reset-public-vftable-gpc-lock --gpu 256 2>&1 | Out-Null; & $cli reset-public-vftable-offset --gpu 256 2>&1 | Out-Null; & $cli reset-pstate-global-freq-offset --gpu 256 2>&1 | Out-Null
if ($Mem -gt 0) { & $cli set-pstate-global-freq-offset $Mem --domain memory --pstate P0 --gpu 256 --nvapi 2>&1 | Out-Null }
Copy-Item "$root\$Curve" "$out\curve.csv" -Force; $T=0; $Vc=0; $o = & $cli set-public-vftable-point-offset --gpu 256 --domain gpc --import-csv "$out\curve.csv" 2>&1 | Out-String
$memRb = ((& $cli get-pstate-global-freq-offset --gpu 256 --domain memory --pstate P0 2>&1 | Select-String 'Offset MHz') -replace '\s+',' ')
& $cli get-public-vftable --gpu 256 --domain gpc --output-csv "$out\before.csv" 2>&1 | Out-Null; $pts=@(Import-Csv "$out\before.csv" | ? { [int]$_.delta -ne 0 }).Count
$res=[ordered]@{ tag=$Tag; T=$T; Vc=$Vc; mix=$Mix; mem=$Mem; secs=$Secs; applied=($o -match 'Applied: yes'); offsetPts=$pts; memRb=$memRb.Trim() }
function Fin($verdict,$why) { $res.verdict=$verdict; $res.why=$why; nvidia-smi '-rgc' | Out-Null; $j=($res | ConvertTo-Json -Compress -Depth 4); $j | Set-Content "$out\result.json"; Add-Content "$root\pt-summary.log" "$(Get-Date -f HH:mm:ss) $j"; return }
$expPts = @(Import-Csv "$out\curve.csv" | ? { [int]$_.delta -ne 0 }).Count; if (-not $res.applied -or ($expPts -gt 0 -and $pts -eq 0) -or ($Mem -gt 0 -and $memRb -notmatch "$Mem")) { Fin 'ERROR' 'settings not in effect'; return }
if ($Pin -gt 0) { nvidia-smi '-lgc' "$Pin,$Pin" | Out-Null }; Start-Sleep 2
$toml = if ($Mix -eq 'fast') { "$nv\mem-fast.toml" } else { "$nv\mem-stress.toml" }
$env:NVOC_VERIFY_SLAB_PCT='60'; $t0=Get-Date
$p = Start-Process $stress -ArgumentList '--config',$toml,'--duration',$Secs,'--verify-slab','--verify-resident-interval','1','--verify-continue-on-error','--json-out',"$out\soak.json" -PassThru -RedirectStandardOutput "$out\soak.out" -RedirectStandardError "$out\soak.err" -WindowStyle Hidden
$hist=@{}; $n=0; $wsum=0; $tmax=0; $clkmin=99999; $early=$null; $s0=Get-Date
while (-not $p.HasExited -and ((Get-Date)-$s0).TotalSeconds -lt ($Secs+60)) {
  $q = nvidia-smi '--query-gpu=clocks.sm,power.draw,temperature.gpu,utilization.gpu' '--format=csv,noheader,nounits' 2>&1 | Out-String; $f=$q.Trim().Split(',')
  $vt = (& $cli get-volt-rail-info --gpu 256 2>&1 | Select-String 'Current:\s*([\d.]+)\s*mV' | select -First 1); $mv = if ($vt) { [double]$vt.Matches[0].Groups[1].Value } else { 0 }
  if ($f.Count -ge 4 -and [double]$f[3] -ge 50) { $k="$([int]$f[0])@$mv"; $hist[$k]=1+[int]$hist[$k]; $n++; $wsum+=[double]$f[1]; if ([double]$f[2] -gt $tmax){$tmax=[double]$f[2]}; if ([double]$f[0] -lt $clkmin){$clkmin=[double]$f[0]} }
  if ((Test-Path "$out\soak.out") -and ((Get-Content "$out\soak.out" -Raw -EA SilentlyContinue) -match '\| FAIL')) { $early='first flip'; break }
}
$hung = $false; if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force; if (-not $early) { $hung=$true } }
$txt = Get-Content "$out\soak.out" -Raw -ErrorAction SilentlyContinue; $flips=@([regex]::Matches($txt,'\| FAIL')).Count; $crash=[bool]($txt -match 'ILLEGAL|LAUNCH_FAILED|DriverError')
$ev=@(Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='nvlddmkm';StartTime=$t0} -EA SilentlyContinue).Count
$res.flips=$flips; $res.crash=$crash; $res.events=$ev; $res.hung=$hung; $res.samples=$n; $res.wAvg=$(if($n){[math]::Round($wsum/$n,1)}else{0}); $res.tmax=$tmax; $res.clkMin=$clkmin; $res.elapsed=[int]((Get-Date)-$t0).TotalSeconds
$res.top=@($hist.GetEnumerator() | sort Value -Descending | select -First 6 | % { "$($_.Key)x$($_.Value)" })
& $cli get-public-vftable --gpu 256 --domain gpc --output-csv "$out\after.csv" 2>&1 | Out-Null; $pts2=@(Import-Csv "$out\after.csv" | ? { [int]$_.delta -ne 0 }).Count; $memRb2=((& $cli get-pstate-global-freq-offset --gpu 256 --domain memory --pstate P0 2>&1 | Select-String 'Offset MHz') -replace '\s+',' '); $res.offsetAfter=$pts2
$sj = Get-Content "$out\soak.json" -Raw -EA SilentlyContinue; $cls = if ($sj -match '"classification":\s*"([^"]+)"') { $Matches[1] } else { 'missing' }
$full = ($res.elapsed -ge ($Secs*0.95)); $intact = ($pts2 -eq $pts) -and ($Mem -eq 0 -or $memRb2 -match "$Mem")
$v = if ($flips -eq 0 -and -not $crash -and $ev -eq 0 -and -not $hung -and $cls -eq 'none' -and $n -gt 0 -and $full -and $intact) { 'PASS' } else { 'FAIL' }
Fin $v $(if($early){$early}elseif($crash){'crash'}elseif($hung){'hung'}else{''})




