# The BxOS live ISO

Plan and decisions: [docs/try/live-iso-plan.md](../../docs/try/live-iso-plan.md). The installer it runs: `bxos installer` (COMMAND-CONTRACT.md 13.89).

| Path | What |
| --- | --- |
| `build-iso.sh` | Builds the ISO on this machine's CPU, as root in a privileged Arch container (Arch Linux ARM on aarch64). Its header lists the phases and inputs. |
| `profile/packages.any` | Packages added to archiso's releng (`packages.ARCH` adds a CPU's own). |
| `profile/airootfs/` | Files copied onto the live system: the unattended install unit and the live user. |
| `spike/` | The I7-0 spike (not product code). |

Build it as CI does (job 11 in `.github/workflows/ci.yml`):

```bash
image=archlinux:latest; [[ "$(uname -m)" == aarch64 ]] && image=$(bash scripts/alarm-container.sh)
```

```bash
sudo docker run --rm --privileged -v /dev:/dev -v "$PWD/out:/out" -v "$PWD:/src:ro" -v "$PWD/bxos:/bxos:ro" "$image" bash /src/try/iso/build-iso.sh
```

The first line picks the build container: `archlinux:latest` on x86_64, Arch Linux ARM (made by `scripts/alarm-container.sh`) on aarch64.

It writes `out/bxos-VERSION-ARCH.iso`, its `.sha256`, `out/iso-report-ARCH.txt` and `out/mkarchiso-ARCH.log`.
