# Release signing

`release.pub` is the Ed25519 public key that verifies BxOS releases (made with `scripts/gen-signing-key.sh`). The private key is the GitHub secret `BXOS_SIGNING_KEY` and never lives in the repository.

# Asahi Alarm

`asahi-alarm.asc` is the public key of the Asahi Alarm package repository (fingerprint in `asahi-alarm.fpr`, the one its `asahi-alarm-keyring` package marks trusted). The image factory trusts it for `EDITION=mac` (COMMAND-CONTRACT 13.98) and stops when the fingerprint differs from `ASAHI_KEY`.
