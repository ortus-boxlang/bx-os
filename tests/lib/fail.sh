# fail MSG: prints "FAIL: MSG" on stderr and stops the test. The one home of the helper: harness.sh sources it, and so do tests that take no bxos binary.
fail() { echo "FAIL: $*" >&2; exit 1; }
