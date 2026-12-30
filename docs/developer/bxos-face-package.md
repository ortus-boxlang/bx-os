# The bxos-face package

`packaging/bxos-face` builds face sign-in for x86_64 and aarch64 ([how it works](../desktop/face-sign-in.md)). It is published in the `[bxos]` package repository with the other BxOS packages. It is not in the Try image or the ISO.

## What is in it

| Folder or file | What it is |
|---|---|
| `src/Main.bxs`, `src/bxface/` | The BoxLang program: the commands (`bxface/commands`), the face checks, templates, models and lockouts (`bxface/models`) and the socket service (`bxface/service`). |
| `src/native/` | The Rust module MatchBox links into the program: `face.rs` (V4L2 capture, the IR light through the UVC extension unit, YuNet and SFace with ONNX Runtime) and `wire.rs` (the socket and SO_PEERCRED). It sits next to `Main.bxs` because MatchBox looks for `native/` there. |
| `pam/` | `pam_bxos_face.so`, a Rust cdylib with no dependencies. `pam/examples/face_socket.rs` is the test helper (a fake service and a client). It is never packaged. |
| `systemd/` | `bxos-face.socket` and `bxos-face.service`. |
| `models.json` | The two models: Hugging Face repo, commit, SHA-256, size and license. |
| `licenses/` | YuNet (MIT), SFace (Apache-2.0), ONNX Runtime (MIT) and ort (MIT). |
| `tests/frames/` | Drawn faces as recorded IR frames: `live/` and a `replay/` where the light changes nothing. No photos of people. |
| `build.sh`, `PKGBUILD`, `bxos-face.install` | The build. |

## Build it

```bash
MATCHBOX=/path/to/matchbox packaging/bxos-face/build.sh dist/face
```

`build.sh` copies `src/` to a scratch folder and runs `matchbox --target native` there. MatchBox compiles the Rust module with its VM and builds the cargo project offline. When crates are missing, the script fetches them and builds again. It then builds the PAM module with cargo and strips both files. You need cargo and the network the first time: crates.io, and cdn.pyke.io for the ONNX Runtime build that ort links in.

| File | Size (x86_64) |
|---|---|
| `bxos-face` | about 70 MB before strip, about 31 MB after |
| `pam_bxos_face.so` | about 0.3 MB |

The PKGBUILD runs `build.sh`. Without `MATCHBOX` it first gets the MatchBox that `box.json` names with `scripts/get-matchbox.sh`. CI job 7 builds the package for both CPUs with `scripts/build-packages.sh` and checks that the program, the PAM module and the units are in it. Job 7b builds the program on x86_64 and runs the tests.

Keep `pkgver` in the PKGBUILD equal to the version in `src/bxface/core/Out.bx`. `tests/face-cli-test.sh` checks it.

## Tests

| Test | What it covers |
|---|---|
| `tests/face-pam-test.sh [TARGET]` | The PAM module with pamtester and the fake service: a match, nomatch, unavailable, a garbage answer, no service, a slow service, an unlisted PAM service and odd user names. Writes two files in `/etc/pam.d` (root or sudo) and removes them. |
| `tests/face-cli-test.sh BINARY` | The program with the drawn frames: status, usage errors, exit codes, the model download from a file mirror and a wrong checksum. With the models it also covers enroll, a match, a replay that fails liveness, no IR light config, a timeout, another face, and the service (who may ask, no score, the lockout). Set `BXOS_FACE_TEST_MODELS=DIR` to use models on disk. Otherwise it downloads the pinned ones, and it skips that part when Hugging Face cannot be reached. |

The accuracy on real faces (LFW) is measured only on a developer machine, never with photos in the repository. See the numbers in [Face sign-in internals](../desktop/face-sign-in.md).

## The models

The models are not in the package. `bxos-face models fetch` downloads each file from its pinned commit, checks its SHA-256 and only then moves it into `/var/lib/bxos/face/models`. To update a model, change its commit, SHA-256 and size in `models.json` together, and run `tests/face-cli-test.sh`.
