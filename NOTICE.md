# Notice and attribution

This repository contains notes, scripts, data and a byte-level patch description. It contains **no NVIDIA, HP
or third-party binaries**, no firmware and no VBIOS images.

| Tool / source | What we used it for | License | Link |
|---|---|---|---|
| nv-uefi-unlocker (physicsdolphin) | 14 -> 16 SM (TPC) unlock from an EFI stick. **The unlock is their work, not ours.** | GPL-2.0 | https://github.com/physicsdolphin/nv-uefi-unlocker |
| nvoc / nvoc-cli (Skyworks-Neo) | Per-point V/F offsets, memory offset, CUDA stress/verify tool | Apache-2.0 | https://github.com/Skyworks-Neo/nvoc |
| nvidia-vbios-vix-editor (Panchovix) | `nvbios.exe`: verify/edit VBIOS fields | GPL-3.0 | https://github.com/Panchovix/nvidia-vbios-vix-editor |
| nvidia-windows-vbios-vix-loader (Panchovix) | `vbios-loader.exe`: driver-level VBIOS override (exe-to-repo match inferred, not verified) | GPL-3.0 | https://github.com/Panchovix/nvidia-windows-vbios-vix-loader |
| mVolt | Guide used while researching voltage control | none detected | https://github.com/b00nz/mVolt |
| Unigine Heaven 4.0 | Benchmark | proprietary | https://benchmark.unigine.com/heaven (link not verified) |
| 3DMark Time Spy | Benchmark | proprietary | https://www.3dmark.com/3dm/169459525 |
| MSI Afterburner | Applies the V/F curve at logon | proprietary | no link verified |

"VBIOS and firmware (c) NVIDIA / HP. Not distributed here." No affiliation with any of the above.
No third-party GPL code is vendored; scripts only call the tools above.
