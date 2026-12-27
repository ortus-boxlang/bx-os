# BxOS for Fastfetch

Copy the logo file to your existing Fastfetch directory:

```bash
mkdir -p ~/.config/fastfetch
cp bxos-standard-color.txt ~/.config/fastfetch/
fastfetch --logo-type file --logo ~/.config/fastfetch/bxos-standard-color.txt \
  --logo-color-1 '#00FF78' --logo-color-2 '#00F493' \
  --logo-color-3 '#00EDA8' --logo-color-4 '#00E4D0' --logo-color-5 '#00DBFF'
```

To keep your existing configuration, merge only the `logo` object from the included config.jsonc. Or test the supplied config without replacing your original:

```bash
fastfetch --config ./config.jsonc
```

The config expects the standard color logo under ~/.config/fastfetch. For a smaller/larger design, copy the corresponding file and update the source field. Plain *.txt variants use printable ASCII only. Color variants also use Fastfetch's $1 to $5 placeholders.

Fastfetch was not installed in the build environment, so the configuration has been checked against the official schema/documentation, but not executed with the binary. See https://github.com/fastfetch-cli/fastfetch/wiki/Logo-options.
