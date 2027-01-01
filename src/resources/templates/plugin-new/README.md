# @TITLE@

A plugin for BxOS.

```sh
bxos plugins develop . --yes   # run it from this folder; it loads again on every save
bxos plugins validate .        # check it
bxos plugins test .            # run the tests in tests/specs
```

Raise `version` in `plugin.json` for every update: `1.0.1` for a repair, `1.1.0` for something new, `2.0.0` when it works differently. BxOS offers an update only when the version is higher.

The guide: https://bxos.ai/docs/developer/plugins/
