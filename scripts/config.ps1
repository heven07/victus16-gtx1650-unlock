# Shared settings for every script in scripts/. Dot-sourced by each script; returns a hashtable.
# SECURITY: scripts run elevated and execute nvoc-cli, the stressor and ssdiag from these folders.
# Keep them writable by Administrators only (see the README guide). Never point them at a user-writable location.
$root = if ($env:NVUU_ROOT) { $env:NVUU_ROOT } else { 'C:\nvuu' }
@{
  Root    = $root
  Work    = if ($env:NVUU_WORK)   { $env:NVUU_WORK }   else { "$root\work" }     # copy curves\*.csv here
  Nvoc    = if ($env:NVUU_NVOC)   { $env:NVUU_NVOC }   else { "$root\nvoc" }     # nvoc-cli + cli-stressor-cuda-rs + stress tomls
  Ssdiag  = if ($env:NVUU_SSDIAG) { $env:NVUU_SSDIAG } else { "$root\ssdiag.exe" }  # from nv-uefi-unlocker
  GpuId   = 256   # nvoc gpu id (scripts still hardcode 256; confirm with nvoc-cli list)
}