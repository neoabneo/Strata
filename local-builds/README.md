# Builds for the two boxes this fork runs on

These are the build recipes we use on our own two machines, and the numbers each one produced. Nothing in
[`packaging/`](../packaging/) is changed: the official scripts stay as upstream wrote them, and these files sit beside
them so a rebuild here can be compared against a recorded result instead of against a guess.

Every number below was measured by us on the two boxes named, on 2026-12-05 and 2026-12-06.

```
3610/build-avx-cuda12-linux-v2.sh        configure and compile the older-CPU build for the P100
3610/package-avx-cuda12-linux-v3.sh      re-stage and package those same binaries with the CUDA runtime in
5810/build-5810-avx2-cuda12-v1.sh        configure, compile, gate, stage and package the AVX2 build and its reader
5810/deploy-5810-component-v1.sh         put that package where the resolver looks, keeping the old one as a backup
5810/start-strata.sh                     the flags this instance is started with
5810/end-strata.sh                       its stop half: drain the instance `launch` named, by that name
5810/strata-iq3.service                  the 5810's boot unit, the same shape the 3610 runs
5810/install-strata-unit-v1.sh           install that unit, start once, enable only if the start worked
monitor-board-v1.sh / -v2.sh / -v3.sh / -v4.sh  install the patched Monitor over an installed Terminal, md5-guarded
```

| | 5810 | 3610 |
| --- | --- | --- |
| CPU flags from `lscpu` | avx avx2 bmi1 bmi2 f16c fma sse4_1 sse4_2, no AVX-512 | avx f16c sse4_1 sse4_2 |
| Card the engine runs on | Tesla V100-PCIE-16GB, compute capability 7.0 | Tesla P100-PCIE-16GB, compute capability 6.0 |
| CPU code selected | `STRATA_PORTABLE=ON` (the AVX2 baseline) | `STRATA_ISA_FLOOR=avx` with `STRATA_PORTABLE=OFF` (the older-CPU build) |
| CUDA kernels built | sm_60, sm_61, sm_70 + compute_70 virtual | sm_60 + compute_60 virtual |
| Host compiler | gcc-13 / g++-13 | gcc-13 / g++-13 |
| CUDA toolkit | 12.4 | none: the 3610 has the driver only, so its engine was compiled on the 5810 and moved across |
| Engine program | `strata` 214 782 544 bytes, md5 `e14c2b26003f7bcbfa0b531bff1e2047` | `strata` 109 008 272 bytes, md5 `a052c8474366f39307c017a456447b35` |
| Picture reader | `strata-vision` 307 134 000 bytes, md5 `b1828c345d6c478eb564983e13970cb4` | `strata-vision` 7 975 344 bytes, md5 `55fa81bd68a394f996cf7f2a87fbe7a9` |
| Installed component | `strata` dated 2026-12-06 18:38, serving from the engine process started 2026-12-06 19:35 | `strata` dated 2026-12-05 02:44, serving from the engine process started 2026-12-06 09:54 |

`CMakeLists.txt:44-46` refuses `STRATA_ISA_FLOOR` together with `STRATA_PORTABLE`, and `CMakeLists.txt:1898-1926` shows
what each one sets: `STRATA_PORTABLE` turns on ggml's AVX2, FMA, F16C and BMI2 for every PC; `STRATA_ISA_FLOOR=avx`
compiles one ggml-cpu at SSE4.2 + AVX and turns the rest off; with neither flag, `GGML_NATIVE` is on and the build is
for the machine that ran the compiler.

Both builds pin `gcc-13`. CUDA 12.4's supported host compiler ceiling is gcc 13. The first attempt used the box's
default `/usr/bin/c++` (gcc 15): the compile finished and the link failed, `undefined reference to __cxa_call_terminate`
five times over `libstrata_prefill.a` objects - recorded in `build-compile-v1.log` on the 5810.

## The 3610 build: `local-builds/3610/`

`build-avx-cuda12-linux-v2.sh` configures and compiles, `package-avx-cuda12-linux-v3.sh` re-runs the staging, library
collection and packaging over the same binaries. v3 exists because `packaging/collect_libs.py` calls anything resolving
under `/usr/lib/x86_64-linux-gnu` a distribution library, and on Ubuntu the CUDA runtime lives exactly there, so v2's
package left out `libcublas.so.12` and `libcudart.so.12`; the 3610 has the driver's `libcuda.so.1` only and cannot
install them. `--also` forces them in under their sonames.

What that build produced, read from the installed component on the 3610 on 2026-12-06:

```
engine-component.json   build_id "avx1-isa-floor-12.4", archs sm_60 + compute_60, min_driver nvidia 575.51
BUILD.json              {"source": "build-avx-cuda12-linux-v2.sh isa-floor=avx host=gcc-13", "portable": false}
strata                  109 008 272 bytes   md5 a052c8474366f39307c017a456447b35
libstrata_kq.so           8 667 240 bytes
libcublas.so.12         109 604 768 bytes   libcublasLt.so.12 441 938 896 bytes   libcudart.so.12 707 904 bytes
```

The engine says which kernels it picked, from its own log on the 3610:

```
strata generate: EXPERIMENTAL older-CPU build (ggml-cpu for avx): this CPU has no AVX2, so the CPU's experts run on
                 ggml-cpu's kernels - expect it to be slow
strata generate: this CPU has no AVX-512: the expert kernels run on AVX1 128-bit (iq_avx1, the older-CPU build)
```

**One gate in v2 does not prove what its text claims.** Its heading says "no FMA / AVX2 / F16C / BMI2 encodings in the
engine", and it counted zero for `vfmadd*`, `shlx`, `sarx`, `bzhi`, `rorx` and `vpmaskmovd` - but it counted
`vpbroadcastw` 1890, `vpbroadcastd` 1228, `vcvtph2ps` 840, `vpbroadcastb` 200, `vpsllvd` 615, `vpsrlvd` 594,
`vpgatherdd` 776, `shrx` 192 and `vcvtps2ph` 1, which are AVX2 encodings. So an image built with the AVX1 floor still
contains AVX2-encodable code. Measured behaviour, read from the 3610 on 2026-12-06: its installed `strata` is dated
2026-12-05 02:44 with md5 `a052c8474366f39307c017a456447b35`, `ls -l /proc/722669/exe` points at it from the engine
process started 2026-12-06 09:54:47, and the engine's log, the server's log and the kernel journal since 2026-12-05
hold no illegal instruction, while the engine's log names the AVX1 kernels above. Why those encodings are in the image
was not worked out; nothing here depends on them being absent, and the gate should be read as "the CPU path the engine
chose", not as proof that the image holds no AVX2 code.

## The 5810 build: `local-builds/5810/`

`build-5810-avx2-cuda12-v1.sh` builds the engine and the picture reader in one round with the AVX2 baseline, for
sm_60, sm_61 and sm_70. The three architectures are not a preference: `packaging/package_engine.py` refuses a `cuda12`
package without sm_60, sm_61 and sm_70, because that package is the one offered to Pascal and Volta cards.

What it produced, from `build-5810-v1.log` (every stage rc=0) read together with the installed component on 2026-12-06:

```
engine-component.json   build_id "avx2-portable-12.4", archs sm_60, sm_61, sm_70 + compute_70, min_driver nvidia 575.51
BUILD.json              {"version":"0.1.54", "source":"build-5810-avx2-cuda12-v1.sh portable=avx2-floor host=gcc-13",
                         "archs":"60;61;70", "cuda":"12.4", "portable":true, "vision_archs":"60;61;70"}
strata                  214 782 544 bytes   md5 e14c2b26003f7bcbfa0b531bff1e2047
strata-vision           307 134 000 bytes   md5 b1828c345d6c478eb564983e13970cb4
libstrata_kq.so          22 692 632 bytes
libcublas.so.12         109 604 768 bytes   libcublasLt.so.12 441 938 896 bytes   libcudart.so.12 707 904 bytes
package                 1 046 MiB, 9 files, manifest sha256 9150145cd4eab39c8c0396644eaf10671c0fcc4c1cbc4352e80b37f2bb0896ff
```

The picture reader is built in the same round - `tools/vision` configured with `STRATA_VISION_CUDA=ON`,
`STRATA_PORTABLE=ON`, `GGML_CUDA_NCCL=OFF` and the same three architectures - because a reader built for a different
architecture than the engine is the defect in #3669.

**Its gate proved which CPU path the engine chose, and one of its counts is not what the heading expected.** The engine
image carries AVX2-class code (`vpbroadcastw` 2 012, `vcvtph2ps` 895, `shlx` 23, `sarx` 104) and no AMX (`%tmm` 0),
which is what a portable AVX2 build should look like on this CPU. It also contains 19 047 lines of disassembly that use
AVX-512 registers (`%zmm`), on a CPU whose `lscpu` flags show no AVX-512 - the same shape of finding as the 3610's gate
above. `objdump -d` was run over the build's own `strata`, and the installed binary has the same md5 (`e14c2b26…`), so
those are counts of the file that is actually running. What was measured about it: the engine names its own path in its
log (`this CPU has no AVX-512: the expert kernels run on AVX-2 (multi-token for the i-quant gate/up rows)`), the engine
process started 2026-12-06 19:35:22 is still the one serving, and its log, the server's log and the kernel journal hold
no illegal instruction, while the reader built in the same round has no `%zmm` line
at all (4 820 148 lines of disassembly, 16 616 of them using `%ymm`). Why those encodings sit in the engine image was
not worked out; nothing here depends on them being absent.

### Replacing the upstream component on the 5810

`5810/deploy-5810-component-v1.sh` moved the upstream directory to
`/home/nw/strata-engine-backup-20261206-193421/0.1.54-linux-x86_64-cuda-cuda12` and put this package in its place; the
name has to be taken because the resolver looks the component up by its directory name. Rolling back is the reverse
`mv` and a restart. The instance was restarted after that, not by the script.

What is running, measured again on 2026-12-06 after that: `ls -l /proc/159121/exe` (the engine process, started
19:35:22) points at that component path and `md5sum /proc/159121/exe` is
`e14c2b26003f7bcbfa0b531bff1e2047` - that md5 is the proof, since the swap deliberately kept the directory name, and
the `engine started:` lines in `launch/iq3_xxs-200k.engine.log` only show that same unchanged path.

Same-day completion speed through the server's own API - the same prompt ("List the integers from 1 to 400, one per
line"), `max_tokens` 450, `temperature` 0, two runs before the swap and two after, on the same instance and model
(`qwen3.8-flash-next-iq3_xxs`, 200k context, IQ3_XXS on the V100):

| component | completion tokens/s |
| --- | --- |
| the upstream 0.1.54 cuda12 build, before the swap | 44.2, 50.6 |
| this build, after the swap | 44.2, 49.9 |

No measurable difference at that resolution; this build replaces the upstream one so that the flags, the compiler and
the picture reader are ones we recorded, not because it measured faster.

Not tested: prefill speed, long contexts, this reader answering a picture (the instance runs `--vision cpu`, so its
reader is loaded but the CPU path is what serves), and any model other than this quant. Worth knowing: the Terminal's
update feed is still tracked in `components/.updates/state.json`, so a future feed update can install an official
engine over this one - the dated backup directory is the way back.

### Starting and stopping the instance on the 5810

Until 2026-12-14 this box had no systemd unit for the instance (`systemctl list-unit-files | grep -i strata` found
none): it was started by `/home/nw/start-strata.sh`, whose flags are the ones listed at the top of this file.
`strata launch` names the instance it starts after the model and the context it was given - `launch-iq3_xxs-200k` here
- so `5810/end-strata.sh` matches it by that name rather than by a pid, which is stale the moment the launcher or the
terminal holding it closes, and prints `runtime status` first so the operator sees which instance is about to be
drained. Measured on 2026-12-06 with the instance serving: `status` reported `ready instance
3fc2a3cb8bd1458a8874e6f0d94ca672 http://127.0.0.1:8080 config/launch verified generation checked`, `stop` returned
rc=0 with `stopped`, port 8080 closed, no `strata` process remained, and `nvidia-smi` read 0 MiB used on the V100.
Started again through `start-strata.sh`, `/health` answered `status ok` for `qwen3.8-flash-next-iq3_xxs` and
`md5sum /proc/4912/exe` was `e14c2b26003f7bcbfa0b531bff1e2047` - the engine built here, so a stop/start cycle does not
change which component serves. Two things about this pair are worth knowing. A reboot leaves the runtime bookkeeping
behind saying `stale owner_host_lost` while nothing is running, and `runtime stop` returns that entry to `stopped` too
(it printed `stopped` and exited 0 with no process to drain). And `start-strata.sh`'s `launch --restart` does not
restart an instance that is already serving: observed returning rc=0 while the old instance kept serving, which is why
a live restart goes through `strata runtime restart --profile launch-iq3_xxs-200k`.

### The 5810's boot unit, installed 2026-12-14

The reason the box needed one is the gap the paragraph above leaves open: an instance started by `launch` does not come
back on its own. The 5810 rebooted at 2026-12-13 23:17:59 (`uptime -s`), and read afterwards its runtime said `stopped`
with nothing listening on 8080 and no engine process - the instance we had left serving on 2026-12-06 was simply gone.

`5810/strata-iq3.service` is the 3610's unit - read verbatim off that box with `systemctl cat strata-iq3.service` -
with three differences, each one deliberate and named: the `Description` says V100 because that is the card on this
box; `After=` also lists `fan.service`, which exists only here (this tower's cooling law is a userspace daemon, the
3610's is in-kernel), so a 200K model load is ordered after the governor rather than alongside it; and the comments
below the header. Everything else matches byte for byte in shape: `Type=oneshot` + `RemainAfterExit=yes`,
`runtime start --profile launch-iq3_xxs-200k --wait 1800` as `ExecStart`, `runtime stop` on the same profile as
`ExecStop`, `TimeoutStartSec=2000` above that ceiling and `TimeoutStopSec=90`, the same `User`/`Group`/
`WorkingDirectory`/`HOME`/`USER`/`PATH`, `WantedBy=multi-user.target`.

`RemainAfterExit` is the habit worth knowing before using it. The instance is not a child of the unit, so the unit is
`active` only in the bookkeeping sense; stop the instance out of band with `end-strata.sh` and systemd still calls the
unit active, which makes `systemctl start` a no-op and `systemctl restart` the command that really re-runs `ExecStart`.
The other direction is worth knowing too, because it is the good half: the host, the reader and the engine were all
still inside `/sys/fs/cgroup/system.slice/strata-iq3.service` (measured: pids 16930, 16933, 16942, 16952), so
`systemctl stop` leaves nothing behind holding the card.

Installed at 03:50:11 on 2026-12-14 through `5810/install-strata-unit-v1.sh`, md5 `158dac2ddb955e1250dabcaf0f8b4ff4`
on the staged file and on `/etc/systemd/system/strata-iq3.service` (the installer prints both, and it printed
`none` for units matching `strata` before the install, so nothing was overwritten). Measured in the order it ran:
`systemctl start` rc=0 → `active`, `Result=success`, `ExecMainStatus=0`, `NRestarts=0`, `0.0.0.0:8080` listening, and
`/health` answering `status ok` for `qwen3.8-flash-next-iq3_xxs` at 204 800 ctx with `images: true`; `md5sum
/proc/16952/exe` = `e14c2b26003f7bcbfa0b531bff1e2047`, the engine built here, and `/proc/16942/exe` =
`b1828c345d6c478eb564983e13970cb4`, the 307 MB reader from the table below; then `systemctl stop` rc=0 → `inactive`,
8080 closed, no `components/engine` process, `runtime status` printing `stopped`; then `systemctl start` again from
that stopped state, which is the shape a boot takes, rc=0 with `/health` `status ok` and `/proc/18080/exe` the same
`e14c2b26…`. `systemctl enable` created `multi-user.target.wants/strata-iq3.service` and `is-enabled` reads `enabled`.
`/metrics` from that instance carried all 37 `board_*` keys, which also needed the cooling daemon to be live - it was
not, for a reason recorded in `fan/README.md`: that box had booted a new kernel with no DKMS build of the fan module
for it, so the board tiles had nothing to read.

What is still unproven is the same thing unproven on the 3610: an actual cold boot with the unit enabled. Start and
stop from a stopped profile are measured above; the boot itself needs the owner to reboot the box, which on a wifi-only
tower is their call to schedule.

## The picture reader is a different program on each box

Measured on 2026-12-06 from the binaries themselves:

| | 3610, the one installed | 5810, built here | 5810, the upstream package (in the dated backup) |
| --- | --- | --- | --- |
| size | 7 975 344 bytes | 307 134 000 bytes | 155 423 528 bytes |
| `readelf -d` NEEDED | libgomp, libstdc++, libm, libgcc_s, libc | libcudart.so.12, libcublas.so.12, **libcuda.so.1**, libstdc++, libm, libgcc_s, libc | the same seven |
| CUDA in the disassembly | none | 587 lines mention `cublas`, 8 772 mention `__cudaRegister` | not measured |
| `%ymm` / `%zmm` lines | 5 731 / 0 | 16 616 / 0 | not measured |
| AVX2-class `vfmadd231`, `vpbroadcastw`, `shlx`, `bzhi` | 0 / 0 / 0 / 0 | 0 / 170 / 23 / 0 | not measured |

So the reader on the 3610 is CPU-only and holds no AVX2 instruction in the whole image, while both readers on the 5810
link the CUDA runtime and the driver. That 3610 file is dated 2026-12-06 09:51, later than every other file in its
component (2026-12-05 02:44), and the package we built for that box contains no reader at all, so it was placed there
separately; its build command was not recorded and no build tree for it is left on either box, which is why the row
above records what the binary is rather than how it was made. The upstream 0.1.54 reader's build command was not
recorded either; `tools/vision/CMakeLists.txt:32,47-52` makes `STRATA_PORTABLE=ON` the default and turns AVX2 on with
it, and `setup.py` is documented there as passing `-DSTRATA_PORTABLE=OFF` "which builds for the PC it runs on".
Ours records its own architectures (`BUILD.json`: `vision_archs "60;61;70"`) and is
151 710 472 bytes bigger than the upstream one, which was not explained; what it changed is that the picture path is now
built from the same source, flags and compiler as the engine next to it. It is also a drop-in: the component's
`engine-component.json` lists six files and does not list `strata-vision`, and the Terminal still starts the reader
from it.

## Monitor patch: `local-builds/monitor-board-v1.sh`, `-v2.sh`, `-v3.sh`, `-v4.sh`

Each installs the patched Monitor files (`serve/telemetry.py`, `serve/web/app.js`, and from v2 also the placeholder
comment in `serve/web/index.html`) over an installed Terminal: each checks the md5 of every file it is about to replace
against the exact build the patch is written on, copies the originals into a dated backup directory, and re-compiles
`telemetry.py` with the Terminal's own Python, restoring the backups and deleting the stale `__pycache__` entry if that
fails. `app.js` and `index.html` are read from disk on every request, so a page change lands on a browser reload;
`telemetry.py` is imported when the server starts, so the board readings need an instance restart.

v1 added the four board tiles (CPU, DIMM and ambient temperature and the card-header fan) and the sparkline fill that
closes per stretch of samples so a gap has nothing under it. v2 adds the board's own three headers: the reader now
takes every header line the controller prints - HDD1 and SYS1/SYS2/SYS3, matched by the name each controller writes
because the T5810 indexes them 2/3/4 and the T3610 1/2/3 - and publishes each header's RPM, asked gear, reported gear
and the RPM band from its firmware nominal table; the Monitor charts every one of them, each scaled to its own band
top rather than the constant 8500 the card's chart used before.

v3 adds the CPU header's own fan tile and makes the CPU temperature tile and the chart under it agree. Before it the
tile showed the hottest reading available while its chart drew the SMM index alone - on the 3610 those were 26 °C and
19 °C at the same second (package DTS versus SMM index 0). The reader now publishes one `board_cpu_max`, which is the
reading the controller itself says it steers on where it says so, and otherwise the hottest reading that controller
has; the tile and `sp-cpuT` both draw it. On the 5810 `board_cpu_max` equals the daemon's published `cpu_used` exactly
(57 = 57 measured 2026-12-06), so the rule is checked against a controller that states its own choice and against one
that does not. Its fan row is also one loop now, so the card, CPU1 and SYS1-3 tiles share one sub-line shape and each
names the index it was published under.

Measured live from each serving instance on 2026-12-06 after both installs, reading `/metrics` with the key held in a
variable on the box and never printed:

| | 3610 (`/sys/p100fan/state`, mode `auto`) | 5810 (`/run/fan/state`, mode `hold`) |
| --- | --- | --- |
| CPU temp, one number for tile and chart | 26 (SMM index 0 reads 19) | 57 (= the daemon's own `cpu_used`) |
| DIMM | 32 | 23 |
| ambient | 13 | no reading (see below) |
| CPU1 fan | 992 rpm at header 0, band 0/1000/4520/5520 | 999 rpm at header 0, same band |
| card fan | 2503 rpm at header 6, band 0/1143/5831/6831 | 1461 rpm at header 6, same band |
| SYS fans | 608 / 591 / 606 at headers 1/2/3, top 5260 | 5046 / 4847 / 5051 at headers 2/3/4, top 6000 |

Every one of those eight board series had a full 60-sample history in both payloads. The 5810's ambient tile reads
"no reading from that sensor" because its controller publishes `amb -`, and that is the firmware, not a wiring gap:
`fan census` on that box enumerates every temperature index the SMM interface answers, and only 0 (type 0, CPU) and
1/2/3 (type 2, memory) carry a value; 4 through 8 report type 255 with no value at all, and the only other entry -
index 11 - answers the number 2 with type 255, which is a placeholder rather than a room temperature in a case whose
CPU is reading 46. So `/etc/fan/5810.toml`'s `amb_temp = []` is a measurement, and the tile's note is the honest
answer on that machine. The 3610 does have ambient: its `amb_temp = [4, 5]` gives 13 °C.

The installs themselves: on the 3610 `monitor-board-v3.sh` rc=0 with the originals in
`/home/nw/strata-monitor-board-backup-20261206-205524`, then `systemctl restart strata-iq3.service` rc=0 at 20:56:18,
the instance answering `/health` within ~10 s, and `md5sum /proc/932372/exe` still `a052c8474366f39307c017a456447b35` -
our AVX1 build, so the restart did not change which engine serves. On the 5810 the same script rc=0 with backups in
`/home/nw/strata-monitor-board-backup-20261206-205800`, and `strata runtime restart --profile launch-iq3_xxs-200k` rc=0
("ready instance 42767741b5e34c0584614c7557cdda59"); `md5sum /proc/180925/exe` is
`e14c2b26003f7bcbfa0b531bff1e2047`, our AVX2 build. `/home/nw/start-strata.sh` on the 5810 was observed not to restart
a server that is already running - it returned rc=0 and left the old payload serving - which is why the instance
restart goes through `strata runtime restart`.

What the v2 round measured on the 5810, with its own `fan` daemon and its serving instance: `/metrics` carried
`board_fan_sys1_rpm`, `board_fan_sys2_rpm` and `board_fan_sys3_rpm` as live readings with 60-sample histories, and the
page built its then-15 tiles at one card height (167 px) with every sub-line on one line. The four fan charts were
drawn from a payload captured off that server. In it the card fan read 1,663 rpm with its 1,632-8,097 rpm stretch
visible as a step, and the three system fans read 617 / 598 / 607 rpm; none of the four 60-sample series had a hole. At
idle a system fan's fill measures 4.5-4.7 px of the 32 px chart, because those fans run near 600 rpm of a 6 000 rpm
band; the step when the law raises them is what the chart is scaled to show. The same reader applied to the T3610's
in-kernel law, read from `/sys/p100fan/state` only, gave 545 / 515 / 519 rpm at headers 1 / 2 / 3 with its own band
(0/600/4260/5260). Nothing had been installed on the 3610 at that point; the two paragraphs above are what replaced
that state.

v4 fixes a layout defect the v3 fan row introduced, and it was found by measuring the rendered page rather than by
reading the code. At the viewport used (`innerWidth` 713 px) the Monitor's grid is two 324.5 px columns, which leaves
283 px for a tile's sub-line, and the five fan sub-lines needed 389-467 px of text - so every one of them wrapped onto
a second line and made its whole grid row 185 px against the other eleven cards' 167. A wrapped row stretches the card
beside it too: the ambient tile measured 185 px while its own text was a single line. v4 keeps every fact and shortens
the sentence - the owner is `law` or `BIOS`, and the gear readback is printed only where it disagrees with what was
asked (`low → high`), which is the only case where the two differ. Measured again on the same two payloads: 16 cards,
all 167 px, every sub-line one line, the hold-mode payload rendering `header 0 · law low · cpu 59°`,
`header 6 · law low → high · card 48°` and `header 2 · law high`, the auto-mode one `header 0 · BIOS auto · cpu 28°`
and `header 1 · BIOS auto`. Only `serve/web/app.js` changed, so no instance restart was involved, and that the servers
are really serving it is `md5sum` of `/web/app.js` fetched from each instance - `ed75e23951c38d185beec8bc39945c0b` on
both, matching the staged file. Its backups are `/home/nw/strata-monitor-board-backup-20261206-212858` on the 5810 and
`…-212915` on the 3610.
