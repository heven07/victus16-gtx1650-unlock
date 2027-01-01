# Unlock and tune a Turing mobile GPU (GTX 1650 Mobile, HP Victus 16)

Three changes to a laptop GPU, with scripts and measured numbers:

1. **Unlock the fused-off SM**: 14 -> **16 SM** with [nv-uefi-unlocker](https://github.com/physicsdolphin/nv-uefi-unlocker).
2. **Edit the VBIOS**: clock cap removed, **50 W default / 75 W maximum**, 67.5 A VRM limit. Loaded at boot, not flashed.
3. **Tune the V/F curve**: the lowest stable voltage per frequency, built into one curve, plus **+900 MHz memory**.

> **Warning.** 75 W / 67.5 A is far beyond what this laptop was built for, on a 150 W charger, with no VRM temperature
> sensor. It can crash, corrupt data or damage hardware. Your risk.

Tested on an **HP Victus 16-e0xxx (board 88EB)**: GTX 1650 Mobile (TU117, `10de:1f9d`, subsystem `103C:88EB`,
4 GB GDDR6), Ryzen 5 5600H, Windows 11, driver 617.42, VBIOS 90.17.73.00.34. That is the only hardware I had.
The same method should apply to other Turing mobile GPUs: the unlocker supports Turing, and `nvbios` exposes the same
power, clock and current fields in other Turing VBIOSes. The byte patch in `vbios/` is for this exact VBIOS (the
patcher checks the hash), so for another card you make your own edits with the fields listed below.

## Results

| | Stock | This setup |
|---|---|---|
| SMs | 14 | **16** |
| Power limit | 50 W / 53.97 A | **50 W default, 75 W maximum (Afterburner 150%), 67.5 A** |
| Max GPU clock | 1785 MHz | 2010 MHz on the tuned curve (2100 allowed by the ROM) |
| Memory | 6000 MHz effective | **6900 MHz** (+900) |
| Idle | - | P8, 300 MHz core, about 6 W |
| 3DMark Time Spy | - | **4,687 overall, 4,461 graphics, 6,584 CPU** ([result](https://www.3dmark.com/3dm/169459525)) |

**Unigine Heaven 4.0**, 1280x720 windowed, High, tessellation normal, no anti-aliasing, same PC. Each step adds one change:

| Step | Score | FPS avg / min / max | Result |
|---|---|---|---|
| Bare stock: stock VBIOS, 14 SM, 50 W, 1785 MHz cap | **3550** | 140.9 / 9.3 / 337.1 | [image](images/heaven-1-stock-14sm.png) |
| + SM unlock (16 SM) | **3785** (+6.6%) | 150.3 / 31.9 / 346.4 | [image](images/heaven-2-16sm.png) |
| + power 60 W | **4011** (+13.0%) | 159.2 / 31.5 / 359.1 | [image](images/heaven-3-16sm-60w.png) |
| + 70 W, clock cap removed | **4273** (+20.4%) | 169.6 / 37.5 / 385.3 | [image](images/heaven-4-16sm-70w.png) |
| + 75 W, undervolt curve | **4294** (+21.0%) | 170.5 / 35.7 / 386.5 | [image](images/heaven-5-16sm-75w-uv.png) |

The last two rows were measured on an earlier ROM build (same power and clock-cap edits, plus a fixed +150 MHz shift in
the V/F base that the published patch does not have), with memory at stock. Curve A and memory +900 have not been run
in this no-AA configuration.

**Controlled series, 8x MSAA (Heaven) and FurMark 2.** Heaven 4.0 at 1280x720 windowed, High, 8x AA, tessellation normal.
FurMark 2 `furmark-gl` at 1080p, 60 s benchmark. One run per row, background apps closed, memory stock (+0), each
configuration applied from a fresh boot with the V/F curve reset:

| Step | Heaven | FurMark 2 | Avg core clock (Heaven) | Result |
|---|---|---|---|---|
| Bare stock: 14 SM, stock VBIOS, 50 W | 2575 | 2562 | 1694 MHz | [image](images/heaven-msaa-1-bare-stock.png) |
| + SM unlock (16 SM), stock VBIOS | 2716 (+5.5%) | 2556 (-0.2%) | 1655 MHz | [image](images/heaven-msaa-2-16sm-stockrom.png) |
| + patched VBIOS (75 W, clock cap removed), stock V/F curve | 2946 (+14.4%) | 3200 (+24.9%) | 1895 MHz | [image](images/heaven-msaa-3-75w-stock-curve.png) |
| + undervolt curve A | **3002 (+16.6%)** | **3307 (+29.1%)** | 1988 MHz | [image](images/heaven-msaa-4-75w-curveA.png) |

With the 50 W stock VBIOS both tests sit at the power limit, so the extra SMs mostly show up as lower clocks in FurMark.
The patched VBIOS removes that limit.
**Time Spy details:** GPU clock 2,025 MHz max, 1,934 MHz average (default 1,380), memory 1,725 MHz (+900), GPU
average 59 C, driver 32.0.16.1742. 3DMark flags the run **invalid** ("NVIDIA driver settings were modified during the
benchmark"), which is expected with a VBIOS override plus V/F and memory offsets, so it is not ranked. The highest
valid Time Spy score I found for a GTX 1650 (Notebook) on 3DMark's search was 4,563 overall / 4,313 graphics
(i7-9750HF). That list hides invalid runs and has no desktop cards, so I make no "fastest 1650" claim.

**Stability:** 60 s of full CUDA load at about 74 W and 55 C, with memory verification on, gave no errors, driver
resets or crashes. The per-frequency voltages below each passed a 6 min + 5 min soak with zero bit flips. The
assembled curve is zero-margin and tuned to one chip; it has not had a long full-curve validation. Add voltage if
your card misbehaves.

## How it works

**SM unlock.** A FAT32 USB stick runs a shim + MOK-signed EFI loader before Windows. It reads `tx.ini`, enables the
fused-off TPC, then chainloads Windows. [`tx.ini`](tx.ini): `tpc_unlock = all-off` and a 5 s auto-run. It is
**volatile**: the state is lost when the GPU loses power, so every boot needs the stick. Use Restart, never Shut
down. The unlock is that project's work, not mine.

**VBIOS.** Stock power and clocks are capped in the VBIOS. The patched ROM cannot be flashed (the GPU verifies a
signature), so it is loaded at boot by a driver-level override, which needs a restart.
[`vbios/patch-1f9d.json`](vbios/patch-1f9d.json) lists every changed byte (41 of them); `vbios/apply_patch.py` applies
it to **your** dump and refuses any other input. ROMs are not distributed. Fields changed (names as in `nvbios`):

| Field | Stock | Patched | Offset |
|---|---|---|---|
| P-state max clocks: GPC / XBAR / SYS / NVD | 1785 / 1710 / 1800 / 1650 MHz | 2100 / 2010 / 2115 / 1950 MHz | 0x1f8a8-0x1fa0c |
| Virtual P-state | 1785 MHz | 2100 MHz | 0x1fa8c |
| `runtime_power_limit_unlock` | ff | 02 | 0x237cb |
| `power_max_w` | 50 W | **75 W** | 0x2387b |
| `power_default_w` | 50 W | 50 W (unchanged) | 0x23877 |
| `nvvdd_output_ocp_*_ma` | 53.97 A | **67.5 A** | 0x23b4d, 0x23b51 |
| image checksum | a2 | 09 | 0x493ff |

With a 50 W default and 75 W maximum, Afterburner's power-limit slider reaches 150% (= 75 W). Set 150% in the
profile or run `nvidia-smi -pl 75`, otherwise the card stays at 50 W. Keep the V/F base at factory: editing the V/F
equation constants (around 0x22154) shifts every curve. Only absolute voltage/frequency pairs transfer between ROM
bases, never MHz offsets.

**V/F curve.** For each frequency, find the lowest voltage that passes a CUDA memory soak with zero verification
errors (any single bit flip fails), then put all the points into **one** curve, not flat-tops. Clock is pinned with
`nvidia-smi -lgc` during tests. Warm GPUs run 15-30 MHz off the labelled bin, and the factory base also shifts with
temperature (a cold card reads up to 45 MHz higher), so compare applied **offsets**, not live frequencies.

Minimum voltage per frequency on my chip (data: `curves/pfind-vmin-main.csv`, `curves/pfind2-vmin.csv`):

| MHz | mV | MHz | mV | MHz | mV |
|---|---|---|---|---|---|
| 1080 | 593.75 | 1590 | 731.25 | 1890 | 887.5 |
| 1170 | 612.5 | 1650 | 750 | 1950 | 962.5 |
| 1260 | 625 | 1710 | 775 | 1965 | 962.5 |
| 1350 | 650 | 1770 | 806.25 | 1980 | 993.75 |
| 1440 | 675 | 1830 | 850 | 1995 | 1018.75 |
| 1530 | 700 | | | 2010 | 1043.75 |

2070 MHz needed more than 1050 mV, so 2010 MHz is the top of the curve. The assembled curve is
[`curves/curve-final-A.csv`](curves/curve-final-A.csv); [`curves/no150-curve.csv`](curves/no150-curve.csv) is the factory
curve.

## Guide

Run PowerShell as administrator. The scripts execute tools from one folder, so make it admin-only-writable:

```powershell
$env:NVUU_ROOT = 'C:\nvuu'      # nvoc-cli, the stressor and ssdiag go here; see scripts\config.ps1
mkdir $env:NVUU_ROOT\work; copy curves\*.csv $env:NVUU_ROOT\work
icacls $env:NVUU_ROOT /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX'
```

**1. Back up and check.** Confirm the IDs (`Get-PnpDevice -Class Display | % InstanceId`). Dump your VBIOS with
NVIDIA's NVFlash from a console window: `nvflash64 --save original.rom`. Its SHA-256 must equal `input_sha256` in
`vbios/patch-1f9d.json`; if not, stop and use `nvbios` (below) instead. Note the baselines: 14/16 SM in `ssdiag`,
50 W in `nvidia-smi -q -d POWER`.

**2. Unlock 16 SM (every boot).** Follow [nv-uefi-unlocker](https://github.com/physicsdolphin/nv-uefi-unlocker) for
Turing: enable GPU firmware, build the stick with its `make-usbroot.ps1` using your own driver's firmware, enrol your
own MOK for Secure Boot, copy `tx.ini` to the stick root. Find the stick's entry with `bcdedit /enum firmware`, arm
it, then **Restart**: `bcdedit /set '{fwbootmgr}' bootsequence '{GUID}'`. `ssdiag` must say `16/16 SM`.

**3. Patch and load the VBIOS.**
```powershell
python vbios\apply_patch.py original.rom patched.rom
vbios-loader load patched.rom      # Panchovix's loader; then restart through the stick
```
The card comes up at the 50 W default. Raise it (Afterburner 150% or `nvidia-smi -pl 75`).
For a different VBIOS: `nvbios fields your.rom` lists the editable fields, and
`nvbios edit in.rom out.rom --set power_max_w=75 --expect-sha256 <hash>` writes them and fixes the checksum.

**4. Apply curve and memory.** Reset, then memory, then curve (each reset clears both, so the order matters):
```powershell
scripts\apply-curve.ps1 -Curve curve-final-A.csv -Mem 900
scripts\verify-setup.ps1            # PASS/FAIL on SM count, max power, applied V/F offsets
```
For a per-boot result, apply the same curve and +900 memory in MSI Afterburner's profile applied at logon. Check
that Afterburner's global core offset is 0 so it does not stack on the curve, and that its startup curve matches
the profile. Offsets are volatile: a driver reload or device disable/enable clears them. `nvoc` reports a 0 MHz
memory offset even when +900 is applied; check the clock at P0 under load (6900 MHz) instead.

**5. Tune your own chip (optional).** `scripts\pfind.ps1` and `pfind2.ps1` search the minimum stable voltage per
frequency (they run `ptest.ps1`), `buildcurve.ps1` merges the results into one curve, `ctest.ps1` soaks a full
curve. Put the `stress\*.toml` files next to `nvoc-cli`. Add margin if you see any error.

**Rollback.** `nvoc-cli reset-public-vftable-offset --gpu 256`, `vbios-loader unload`, restart without the stick.
`scripts\verify-setup.ps1 -ExpectWatts 50` should then show 14/16 SM and a 50 W maximum.

## What is in the repo

`tx.ini` (stick config) - `vbios/` (patch spec, patcher) - `curves/` (factory curve, tuned curve, Vmin data) -
`scripts/` (apply, verify, search, soak) - `stress/` (stress configs) - [`NOTICE.md`](NOTICE.md) (credits, licenses).

## Credits

SM unlock: [nv-uefi-unlocker](https://github.com/physicsdolphin/nv-uefi-unlocker) (GPL-2.0). V/F offsets and the
memory-verifying stress tool: [nvoc](https://github.com/Skyworks-Neo/nvoc) (Apache-2.0). VBIOS editor and boot-time
override loader: Panchovix's [vix editor](https://github.com/Panchovix/nvidia-vbios-vix-editor) and
[vix loader](https://github.com/Panchovix/nvidia-windows-vbios-vix-loader) (GPL-3.0). Scripts here are MIT, text and
data CC BY 4.0. No NVIDIA or HP firmware is included. No affiliation with any of the above.
