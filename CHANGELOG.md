# Changelog

All notable changes to BxOS are documented in this file. A merge to `main` releases what is under Unreleased (docs/developer/release-and-docs.md).

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- **Release flow**: development builds `1.0.0-snapshot+BUILD` for the beta channel; a merge to `main` releases `1.0.0` on the stable channel with tag `v1.0.0` and a GitHub release, then development moves to the next minor.
- **Build identity**: `bxos version` and `bxos about` show the build id, the commit and the build date; a Try image records its own build id, date and commit, and the bxos build it ships, in `/usr/lib/bxos/full-os.json`.
- **Try images**: built nightly when development changed, on the 1st of each month and by hand as `X.Y.Z-snapshot` (beta), and with every release as `X.Y.Z` (stable).
- **VM guests**: `bxos vm guest status|setup|folders|mount|session` for QEMU/KVM, UTM, VMware, VirtualBox, Hyper-V, Parallels and Apple Virtualization; Try images ship every hypervisor's guest tools (each runs only on its own hypervisor), and Hyprland starts the guest helper and turns animations off once inside a VM.
