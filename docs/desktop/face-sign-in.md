---
title: Face sign-in internals
order: 9
summary: How the bxos-face service, its PAM module, the IR light check and the face models work together on the login screen.
---

# Face sign-in internals

Face sign-in lets you sign in on the login screen by looking at an IR camera. You set it up with `bxos security face` (see [Security center](security.md)). This page shows what runs underneath. It is off by default, and the password always works.

`bxos security face on` installs the bxos-face package when it is missing. The installer's Extras page ("Sign in with your face") and Setup's Input extras page offer it only with an IR camera. They turn it on for the login screen, and you set up your face after the first sign-in, in the Security center.

```mermaid
flowchart LR
  G["Login screen (greetd)"] --> P["pam_bxos_face.so"]
  P -->|"one JSON line"| S["/run/bxos/face.sock"]
  S --> F["bxos-face serve"]
  F --> C["IR camera and IR light"]
  F --> M["Face models"]
  F --> T["/var/lib/bxos/face"]
```

The login screen asks the PAM module, the module asks the service over a socket, and only the service touches the camera, the models and the stored faces.

## The parts

| Part | Where | What it does |
|---|---|---|
| `pam_bxos_face.so` | `/usr/lib/security` | Sends `{"op":"verify","user":U,"service":S}` to the socket and waits up to `timeout=` seconds. Only `{"result":"match"}` signs in. Anything else falls through to the password. It only answers for the PAM services in `services=`, and it refuses odd user names before asking. |
| `bxos-face.socket` | systemd | Listens on `/run/bxos/face.sock` (mode 0666) and starts the service on the first request. |
| `bxos-face serve` | `/usr/lib/bxos/bxos-face` | Answers one request at a time and exits after 30 seconds without one. It runs as root with no capabilities, no network, only video devices and only its state folder writable. |
| `bxos-face status`, `models fetch`, `enroll`, `verify`, `delete` | the same program | The steps `bxos security face` runs as root (`bxos admin run`). |

## Who may ask

The service learns who connected from the socket itself (SO_PEERCRED):

- Root (the login screen) may ask about any user. Any other user may only ask about themselves.
- Only root may enroll, delete or read the status.
- A verify answer is `match`, `nomatch` or `unavailable`. It never carries a score.
- `unavailable` covers everything else: no camera, no models, no face in time, an unlisted service, another user, or a locked user. So the answer tells an attacker nothing more.
- 5 failed checks in a row turn face sign-in off for that user for 10 minutes. The lock is kept in `/var/lib/bxos/face/.lockout.json` because the service exits when idle. A match or `delete` clears it.
- The service answers only for the `greetd` PAM service, as the PAM module does. Never for sudo, polkit, Security center changes or disk unlock.

## One check

1. The service switches the camera's IR light on and off, in a random order, and takes a frame each time. The first frames after each switch are dropped.
2. YuNet finds the face and its 5 landmarks. The face is aligned to 112 by 112 pixels.
3. SFace turns it into 128 numbers (the embedding).
4. Liveness: the skin between the eyes and the mouth must be at least 20 levels brighter, and 1.4 times as bright, with the light on. A screen or a print does not change with the light, so it fails.
5. The cosine similarity with each stored pose is compared with 0.36.
6. A match needs 3 live frames at or above 0.36, within 4 seconds and 10 faces.

Without an IR light config there is no off frame. Liveness then always fails, so the check never matches.

## The IR light config

Most Windows Hello cameras switch their IR light through a UVC extension unit. The unit, the selector and the bytes differ between cameras. bxos-face reads them from `/etc/bxos/face/emitter.json`:

```json
{ "device": "/dev/video2", "unit": 14, "selector": 6, "on": [1, 3, 3, 0, 0, 0, 0, 0, 0], "off": [1, 3, 0, 0, 0, 0, 0, 0, 0] }
```

`device` is optional. Without it bxos-face picks the first camera that streams grey frames. The values in the example are an illustration, not a known camera. Finding them for a camera is part of the first test on real hardware.

## Stored faces

- `/var/lib/bxos/face/USER.json`, mode 0600 in a 0700 folder: `{ schema, user, created, poses: [ { name, embedding } ] }`. Five poses of 128 numbers each. No pictures are kept.
- Each pose is the average of up to three live frames.

## The models

| Model | Size | License | Source |
|---|---|---|---|
| YuNet 2023mar (finds faces) | 0.2 MB | MIT | `opencv/face_detection_yunet` on Hugging Face |
| SFace 2021dec (recognizes them) | 38.7 MB | Apache-2.0 | `opencv/face_recognition_sface` on Hugging Face |

The package ships `/usr/share/bxos-face/models.json` with the pinned commit, the SHA-256 and the size of each file. `bxos-face models fetch` downloads them to `/var/lib/bxos/face/models` on the first Turn on, and keeps a file only when its SHA-256 matches. `BXOS_FACE_MODELS_URL` can point at a mirror that holds the files by name. ONNX Runtime (MIT) runs them and is linked into the program. The license texts are in `/usr/share/licenses/bxos-face`.

## Accuracy and speed so far

Measured through the real bxos-face program, with LFW photos turned grey to look like IR frames. This is not an IR camera.

| Measure | Result |
|---|---|
| Pairs (1,100 same person, 1,100 different) | 2,200, a face found in all 4,400 photos |
| Accuracy at 0.36 | 98.2% |
| False accepts at 0.36 | 0 of 1,100 |
| False rejects at 0.36, one frame | 40 of 1,100 (3.6%) |
| Time per frame pair, x86_64, one core | 58 ms, decoding the pictures included |

Still to measure on a laptop with an IR camera: accuracy on real IR frames, the IR light control, liveness against a screen and a print, and the speed on aarch64.

## Test settings

| Variable | Default | Use |
|---|---|---|
| `BXOS_FACE_STATE` | `/var/lib/bxos/face` | Faces, lockouts and models. |
| `BXOS_FACE_FRAMES` | (the camera) | A folder of `NNN-on.png` and `NNN-off.png` pairs used as the camera, in a loop. |
| `BXOS_FACE_EMITTER` | `/etc/bxos/face/emitter.json` | The IR light config. |
| `BXOS_FACE_MODELS_JSON` | `/usr/share/bxos-face/models.json` | The pinned model list. |
| `BXOS_FACE_MODELS_URL` | Hugging Face | A mirror (https or file). |
| `BXOS_FACE_SOCKET`, `BXOS_FACE_IDLE` | `/run/bxos/face.sock`, 30 | The socket when systemd does not hand one over, and the idle exit in seconds. |
| `BXOS_FACE_DEVICE` | (picked) | A camera device to use. |

How the package is built: [The bxos-face package](../developer/bxos-face-package.md).
