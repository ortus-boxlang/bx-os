# BxOS as a VM guest

BxOS runs as a guest on the common hypervisors. The Try BxOS images ship every hypervisor's own guest tools, as Fedora does, and each tool only runs on its own hypervisor:

- VMware's `vmtoolsd` has `ConditionVirtualization=vmware`.
- VirtualBox's `vboxservice` has `ConditionVirtualization=oracle`.
- The Hyper-V daemons need `/dev/vmbus/hv_*`.
- udev starts the SPICE agent and the QEMU guest agent when their virtio port exists.

On any other BxOS install, `bxos vm guest setup --yes` installs the tools for the hypervisor it is running in.

## Commands

| Command | What it does |
|---|---|
| `bxos vm guest status [--json]` | The hypervisor (from `systemd-detect-virt --vm`), its guest tools, their units and the shared folders |
| `bxos vm guest setup [--yes]` | Installs the guest tools for this hypervisor and CPU, and enables their units |
| `bxos vm guest folders [--json]` | The folders the host shares: virtiofs and 9p tags, VMware shares, VirtualBox shares |
| `bxos vm guest mount NAME [--at=PATH] [--yes]` | Mounts one folder, at `~/Host/NAME` unless `--at` says where |
| `bxos vm guest session` | Starts the hypervisor's session helper. The first time in a VM, it also turns window animations off |

Hyprland runs `bxos vm guest session` at login, but only inside a VM. It is needed because Hyprland does not read the XDG autostart entries that `vmware-user` and `VBoxClient` rely on. Animations go off once because a VM usually draws on the CPU; `bxos appearance animations on` turns them back on.

## What works

Hyprland is a Wayland compositor. Most hypervisors' clipboard and window resize helpers still need X11, so on BxOS those two features are limited. The Try BxOS app does them itself over its own bridge (see [guest package](guest-package.md)).

| Host | Guest tools (x86_64 / aarch64) | Clipboard | Resize with the window | Shared folders | Time, shutdown, pointer |
|---|---|---|---|---|---|
| Try BxOS app | spice-vdagent, qemu-guest-agent (both) | the app's bridge | the app's bridge | virtiofs, 9p | yes |
| QEMU/KVM (virt-manager, GNOME Boxes, Proxmox), UTM with QEMU | spice-vdagent, qemu-guest-agent (both) | no: spice-vdagent needs X11 | not verified (virtio-gpu) | virtiofs, 9p | yes |
| Apple Virtualization (UTM Apple, Tart, Lima vz) | spice-vdagent (aarch64) | no | not verified | virtiofs (UTM's tag is `share`) | yes |
| VMware Workstation and Fusion | open-vm-tools (x86_64 only) | no: copy and paste needs X11 (Broadcom KB 74671) | not verified | vmhgfs-fuse | yes |
| VirtualBox 7.1 and later | virtualbox-guest-utils (x86_64 only) | limited: Wayland clipboard is unreliable outside GNOME and KDE | limited | vboxsf | yes |
| Hyper-V | hyperv (x86_64 only) | no: the enhanced session is Xorg only | no: set the size with `Set-VMVideo` on the host | SMB from the host | yes |
| Parallels | Parallels Tools from the Parallels menu (not packaged) | not verified | not verified | not verified | yes |

"Not verified" means nobody has tested it on BxOS yet. The CI check below covers the QEMU row.

## Shared folders

| Kind | Found in | Mounted with |
|---|---|---|
| virtiofs | `/sys/fs/virtiofs/N/tag` | `sudo mount -t virtiofs TAG PATH` |
| 9p | `/sys/bus/virtio/drivers/9pnet_virtio/*/mount_tag` | `sudo mount -t 9p -o trans=virtio,version=9p2000.L,msize=524288 TAG PATH` |
| VMware | `vmware-hgfsclient` | `vmhgfs-fuse .host:/NAME PATH -o auto_unmount` (no sudo) |
| VirtualBox | `VBoxControl sharedfolder list` | `sudo mount -t vboxsf -o uid=UID,gid=GID NAME PATH` |

## How it is checked

- `tests/vm_guest_test.bxs` covers detection, the catalog, the setup plan, the folders and the mount commands. It also checks that the image factory's package lists match the catalog.
- The "Setup screenshots" CI job boots a Try image under KVM with a QEMU guest agent port, a 9p share and, when QEMU has SPICE, a SPICE agent port. Through the guest agent it checks four things:
  - `bxos vm guest status` reports kvm with its tools installed.
  - The share is listed, mounts, and has the host's file.
  - The SPICE agent's socket is active.
  - The session hook ran.

  The results are in `guest.json` in the job's artifact.
