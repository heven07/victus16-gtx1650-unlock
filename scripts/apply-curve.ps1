# Apply a V/F curve and memory offset in the only order that works, then read both back.
# usage (admin prompt):  .\apply-curve.ps1 -Curve curve-final-A.csv -Mem 900
# Curve is looked up in $Cfg.Work. Offsets are volatile: a driver reload, device disable/enable or reboot clears them.
param([Parameter(Mandatory)][string]$Curve, [int]$Mem = 0)
$Cfg = . "$PSScriptRoot\config.ps1"
$cli = "$($Cfg.Nvoc)\nvoc-cli-v0.3.1-alpha.1-windows-amd64.exe"
$csv = if (Test-Path $Curve) { (Resolve-Path $Curve).Path } else { "$($Cfg.Work)\$Curve" }
if (-not (Test-Path $csv)) { throw "curve not found: $csv" }

# Each reset clears BOTH the curve and the memory offset, so reset first, memory second, curve last.
& $cli reset-public-vftable-gpc-lock --gpu 256 2>&1 | Out-Null
& $cli reset-public-vftable-offset   --gpu 256 2>&1 | Out-Null
& $cli reset-pstate-global-freq-offset --gpu 256 2>&1 | Out-Null
if ($Mem -gt 0) { & $cli set-pstate-global-freq-offset $Mem --domain memory --pstate P0 --gpu 256 --nvapi 2>&1 | Out-Null }
$out = & $cli set-public-vftable-point-offset --gpu 256 --domain gpc --import-csv $csv 2>&1 | Out-String
if ($out -notmatch 'Applied: yes') { throw "curve not applied:`n$out" }

$tmp = Join-Path $env:TEMP 'vf-readback.csv'
& $cli get-public-vftable --gpu 256 --domain gpc --output-csv $tmp 2>&1 | Out-Null
$pts = @(Import-Csv $tmp | Where-Object { [int]$_.delta -ne 0 }).Count
$mem = (& $cli get-pstate-global-freq-offset --gpu 256 --domain memory --pstate P0 2>&1 | Select-String 'Offset MHz') -replace '\s+', ' '
"curve points with offset: $pts"; "memory: $mem"
