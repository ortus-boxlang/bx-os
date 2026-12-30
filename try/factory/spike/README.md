# Factory spike

Throwaway scripts from Phase 1 of the [Try BxOS plan](../../../website/docs/try/plan.md). They prove the approach; the real factory replaces them.

- `build-image.sh`: builds an 8 GiB x86_64 disk from an Arch Linux Archive snapshot (`SNAP=2026/12/01`) in a privileged `archlinux` container: GPT, ESP, btrfs subvolumes, `pacstrap`, Limine, `full-os.json`.
- `add-probe.sh`: adds a unit that reads the `bxostry.host` credential and sends a `hello` on `io.bxos.try.status`, then powers off.
- `host-listen.py`: the host side: waits on the port's socket and saves the first line.

Run (the container needs the image folder at `/out`, the scripts at `/f`, and `/dev`; behind a TLS proxy also its CA at `/ca.crt`):

```bash
docker run --rm --privileged -v "$PWD/try/factory/spike":/f:ro -v "$PWD/out":/out -v /dev:/dev -v /path/to/ca.crt:/ca.crt:ro archlinux:latest bash -c '/f/build-image.sh && /f/add-probe.sh'
python3 try/factory/spike/host-listen.py "$PWD/out/status.sock" "$PWD/out/received.txt" &
qemu-system-x86_64 -machine q35 -m 2048 -smp 2 -nographic \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=vars.fd \
  -drive file=out/bxos-try-spike-x86_64.img,format=raw,if=virtio \
  -smbios "type=11,value=io.systemd.credential:bxostry.host=bxostry.host=windows bxostry.timezone=America/Chicago bxostry.keyboard=us" \
  -chardev socket,path=out/status.sock,server=on,wait=off,id=st -device virtio-serial-pci -device virtserialport,chardev=st,name=io.bxos.try.status
```

`vars.fd` is a copy of `OVMF_VARS_4M.fd`.
