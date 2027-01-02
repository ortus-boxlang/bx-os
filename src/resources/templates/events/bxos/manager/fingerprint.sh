#!/bin/sh
# Prints one line that changes when anything in a plugin's folder changes: every path with its kind and the content of every file, without git's own
# folder. The review keeps it, and the service starts a plugin only when it is still the same.
# Usage: fingerprint.sh FOLDER
cd "$1" || exit 1
export LC_ALL=C
{
	find . -path ./.git -prune -o -printf '%y %p %l\n' | sort
	find . -path ./.git -prune -o -type f -print0 | sort -z | xargs -0 -r sha256sum
} | sha256sum | cut -d ' ' -f 1
