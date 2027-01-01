# Build final curves from pfind-vmin.csv. Mode A = interpolate only; Mode B = explicit 15 MHz bins (+ user point 1785@825).
param([ValidateSet('A','B')][string]$Mode='A', [string]$Out, [string]$Bump='')
$Cfg = . "$PSScriptRoot\config.ps1"
$root=$Cfg.Work
$base = Import-Csv "$root\no150-curve.csv"
$src = @(Import-Csv "$root\pfind-vmin-main.csv") + @(Import-Csv "$root\pfind2-vmin.csv" -EA SilentlyContinue)
$pts = @($src | ? { $_.status -eq 'CONFIRMED' -and $_.Vmin } | % { [pscustomobject]@{T=[double]$_.T; V=[double]$_.Vmin} })
foreach ($kv in ($Bump -split ';' | ? { $_ })) { $t,$m = $kv -split ':'; foreach ($p in $pts) { if ($p.T -eq [double]$t) { $p.V += [double]$m } } }
if ($Mode -eq 'B') { $pts += [pscustomobject]@{T=1785.0; V=825.0} }
$pts = @($pts | sort T)
# enforce monotonic voltage with frequency
for ($i=1;$i -lt $pts.Count;$i++) { if ($pts[$i].V -lt $pts[$i-1].V) { $pts[$i].V = $pts[$i-1].V } }
$Tlo=$pts[0].T; $Thi=$pts[-1].T; $Vlo=$pts[0].V; $Vhi=$pts[-1].V
function VofT($t) { for ($i=1;$i -lt $pts.Count;$i++) { if ($t -le $pts[$i].T) { $a=$pts[$i-1]; $b=$pts[$i]; return $a.V + ($b.V-$a.V)*($t-$a.T)/($b.T-$a.T) } }; return $Vhi }
function TofV($v) { for ($i=1;$i -lt $pts.Count;$i++) { if ($v -le $pts[$i].V) { $a=$pts[$i-1]; $b=$pts[$i]; if ($b.V -eq $a.V) { return $b.T }; return $a.T + ($b.T-$a.T)*($v-$a.V)/($b.V-$a.V) } }; return $Thi }
$bins=@(); if ($Mode -eq 'B') { for ($f=[math]::Ceiling($Tlo/15)*15; $f -le $Thi; $f+=15) { $bins += [pscustomobject]@{F=$f; V=[math]::Ceiling((VofT $f)/6.25 - 1e-9)*6.25} }
  foreach ($p in $pts) { if (-not ($bins | ? { $_.F -eq $p.T })) { $bins += [pscustomobject]@{F=$p.T; V=$p.V} } }
  $bins = @($bins | sort F); for ($i=1;$i -lt $bins.Count;$i++){ if ($bins[$i].V -lt $bins[$i-1].V) { $bins[$i].V=$bins[$i-1].V } } }
$L = New-Object System.Collections.Generic.List[string]; $L.Add('voltage,frequency,delta,default_frequency'); $prev=0
foreach ($r in $base) { $s=[int64]$r.frequency; $v=[double]$r.voltage/1000
  if ($s -le 405000 -or $v -lt $Vlo) { $f=$s/1000 }
  elseif ($v -ge $Vhi) { $f=$Thi }
  elseif ($Mode -eq 'A') { $f=[math]::Floor((TofV $v)/15+1e-9)*15 }
  else { $f=$Tlo; foreach ($b in $bins) { if ($b.V -le $v + 1e-9) { $f=$b.F } } }
  $n=[int64]([math]::Max($f,$s/1000)*1000); if ($n -lt $prev) { $n=$prev }; $prev=$n
  $L.Add("$($r.voltage),$n,$($n-$s),$s") }
[IO.File]::WriteAllLines($Out,$L,(New-Object Text.UTF8Encoding $false))
"built $Mode -> $Out  points: " + (($pts | % { "$($_.T)@$($_.V)" }) -join ' ')

