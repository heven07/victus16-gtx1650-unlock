# Read-only health check on ACTUAL live values (not offset counts). Changes nothing.
# usage:  .\verify-setup.ps1 [-Curve curve-final-A.csv] [-ExpectWatts 75] [-ExpectMem 900]
#   -Curve  : expected V/F curve (absolute MHz per voltage). Looked up in $Cfg.Work unless a path is given. '' skips.
#   -ExpectMem : expected memory offset in MHz (stock max memory clock reads 6001).
param([string]$Curve = 'curve-final-A.csv', [int]$ExpectWatts = 75, [int]$ExpectMem = 900)
$Cfg = . "$PSScriptRoot\config.ps1"
$cli = "$($Cfg.Nvoc)\nvoc-cli-v0.3.1-alpha.1-windows-amd64.exe"
function Show($name, $ok, $detail) { "{0,-6} {1,-24} {2}" -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $name, $detail }

$ss = if (Test-Path $Cfg.Ssdiag) { & $Cfg.Ssdiag 2>&1 | Out-String } else { '' }
Show 'SM unlock (16/16)' ($ss -match '= 16/16 SM') $(if ($ss) { [regex]::Match($ss, '\d+/\d+ SM').Value } else { 'ssdiag not found' })

$q = (nvidia-smi '--query-gpu=name,power.limit,pstate,clocks.sm,clocks.mem,temperature.gpu,clocks.max.mem,clocks.max.sm,power.max_limit' '--format=csv,noheader,nounits' 2>&1 | Out-String).Trim().Split(',') | ForEach-Object { $_.Trim() }
Show "max power limit ($ExpectWatts W)" ([math]::Abs([double]$q[8] - $ExpectWatts) -lt 1) "max $($q[8]) W, currently set to $($q[1]) W (default 50; raise with Afterburner 150% or nvidia-smi -pl 75)"
$maxMem = [int]$q[6]
if ($q[2] -eq 'P0') { Show "memory clock (+$ExpectMem)" ([math]::Abs([int]$q[4] - (6001 + $ExpectMem)) -le 2) "$($q[4]) MHz at P0 (stock 6001, expected $(6001 + $ExpectMem))" } else { "INFO   memory offset           idle ($($q[2])): the offset only shows at P0 under load; nvoc and max-clock readings can stay at stock" }
$nvMem = if (Test-Path $cli) { (& $cli get-pstate-global-freq-offset --gpu 256 --domain memory --pstate P0 2>&1 | Select-String 'Offset MHz') -replace '\s+',' ' } else { 'n/a' }
"       nvoc memory offset: $nvMem"
"       now: $($q[0]) | $($q[2]) | core $($q[3]) MHz | mem $($q[4]) MHz | $($q[5]) C | ROM max core $($q[7]) MHz"

if (-not (Test-Path $cli)) { Show 'V/F curve' $false "nvoc-cli not found in $($Cfg.Nvoc)"; return }
$tmp = Join-Path $env:TEMP 'vf-verify.csv'
& $cli get-public-vftable --gpu 256 --domain gpc --output-csv $tmp 2>&1 | Out-Null
$live = Import-Csv $tmp
$top = $live[-1]
"       live curve: top point $([int]$top.frequency/1000) MHz @ $([double]$top.voltage/1000) mV, $(@($live | ? { [int]$_.delta -ne 0 }).Count) points offset from factory"
if ($Curve) {
  $path = if (Test-Path $Curve) { $Curve } else { "$($Cfg.Work)\$Curve" }
  if (-not (Test-Path $path)) { Show 'V/F curve' $false "expected curve not found: $path"; return }
  # Compare the applied OFFSETS (delta column): exact and independent of temperature.
  # The live frequency column = factory base + delta, and the base moves with GPU temperature (cold runs higher),
  # so frequencies are only informational.
  $exp = Import-Csv $path; $bad = @()
  for ($i = 0; $i -lt $exp.Count; $i++) { if ($live[$i].voltage -ne $exp[$i].voltage -or [int]$live[$i].delta -ne [int]$exp[$i].delta) { $bad += $i } }
  Show 'V/F offsets = expected' ($bad.Count -eq 0) $(if ($bad.Count) { "$($bad.Count)/$($exp.Count) points differ; first at $([double]$live[$bad[0]].voltage/1000) mV (live delta $([int]$live[$bad[0]].delta/1000) MHz, expected $([int]$exp[$bad[0]].delta/1000))" } else { "all $($exp.Count) points match $(Split-Path $path -Leaf)" })
  "       live frequency at top point: $([int]$top.frequency/1000) MHz (expected curve top $([int]$exp[-1].frequency/1000) MHz at the same GPU temperature as the factory table; the base shifts with temperature)"}

