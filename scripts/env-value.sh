#!/usr/bin/env bash
# Print the value of one KEY from a KEY=VALUE env file (e.g. dev.env).
#
# Usage: env-value.sh <env-file> <KEY>
#
# Takes the first "KEY=" line; everything after the first "=" is the value, and
# one pair of surrounding quotes is removed. Exits 1 with a message on stderr
# when the file is unreadable or the value is missing or empty.
set -euo pipefail

prog=${0##*/}

# Check that exactly two arguments were provided.
if [[ $# -ne 2 ]]; then
  echo "usage: $prog <env-file> <KEY>" >&2
  exit 2
fi

env_file=$1
key=$2

# Check that the key name uses valid characters.
if [[ ! $key =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
  echo "$prog: invalid key name: $key" >&2
  exit 2
fi

# Check that the environment file exists and is readable.
if [[ ! -r $env_file ]]; then
  echo "$prog: cannot read $env_file" >&2
  exit 1
fi

value=$(grep -m1 "^${key}=" "$env_file" | cut -d '=' -f2- || true)

# Remove one pair of surrounding double or single quotes.
if [[ $value =~ ^\"(.*)\"$ || $value =~ ^\'(.*)\'$ ]]; then
  value=${BASH_REMATCH[1]}
fi

# Check that a non-empty value was found for the requested key.
if [[ -z $value ]]; then
  echo "$prog: $key is not set in $env_file" >&2
  exit 1
fi

printf '%s\n' "$value"
