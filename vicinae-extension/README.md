# BxRig for Vicinae (spike)

A Vicinae extension that shows BxRig inside the launcher. This is a spike: one command, `BxRig Status`, that runs `bxrig status --json` and lists the result. It proves three things: an extension can run `bxrig`, the build needs no Vicinae restart, and the build output is a small bundle that can be shipped prebuilt.

Build and install (Node 20 or newer):

```bash
cd vicinae-extension
npm install
npm run build
```

`npm run build` writes the bundle to `~/.local/share/vicinae/extensions/bxrig` (`vici build -o DIR` writes it elsewhere). Open Vicinae and search for "BxRig Status". For hot reload while you edit, run `npm run dev` with Vicinae running.

Every command in the extension runs `bxrig ... --json`, so the extension holds no logic of its own: the BxRig CLI is the API.
