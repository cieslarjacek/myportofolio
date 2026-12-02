#!/usr/bin/env bash
# Open or close the SSH tunnel from the workstation to the server.
#
# Usage: ssh-tunnel.sh {open|close} <env-file>
#
# Forwards, all through the server's sshd. Utilized by "make run-app":
# 1. Docker container, LOCAL_RUN=false, config from the vault
#   DOCKER_TUNNEL_BIND:VAULT  -> Vault on the server
#   DOCKER_TUNNEL_BIND:MINIO  -> MinIO on the server
#   DOCKER_TUNNEL_BIND:3380   -> DB_REMOTE_HOST:3380
# 
# 2. native RStudio: LOCAL_RUN=true, config from dev.env
#   127.0.0.1:MINIO           -> MinIO on the server
#   127.0.0.1:3380            -> DB_REMOTE_HOST:3380
#
# A control socket lets "close" end exactly the connection "open" created, instead
# of killing whatever process happens to hold the port numbers.
set -euo pipefail

readonly TUNNEL_CTL="$HOME/.ssh/myportfolio-tunnel.ctl"

prog=${0##*/}
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

usage() {
  echo "usage: $prog {open|close} <env-file>" >&2
  exit 2
}

[[ $# -eq 2 ]] || usage
action=$1
env_file=$2

# Check the arguments before reading any setting.
case $action in
  open | close) ;;
  *) usage ;;
esac
if [[ ! -r $env_file ]]; then
  echo "$prog: cannot read env file: $env_file" >&2
  exit 1
fi

# Helper function to read one setting from the env file.
cfg() {
  "$script_dir/env-value.sh" "$env_file" "$1"
}

target_server="$(cfg VAULT_SSH_USER)@$(cfg VAULT_SSH_HOST)"

tunnel_is_open() {
  [[ -S $TUNNEL_CTL ]] && ssh -S "$TUNNEL_CTL" -O check "$target_server" 2>/dev/null
}

open_tunnel() {
  if tunnel_is_open; then
    echo "Tunnel already open"
    return 0
  fi

  local ssh_port bind vault_port minio_port \
        db_host db_remote_port db_tunnel_port
  ssh_port=$(cfg VAULT_SSH_PORT)
  bind=$(cfg DOCKER_TUNNEL_BIND)
  vault_port=$(cfg VAULT_SSH_TUNNEL_PORT)
  minio_port=$(cfg MINIO_SSH_TUNNEL_PORT)
  db_host=$(cfg DB_REMOTE_HOST)
  db_remote_port=$(cfg DB_PORT)
  db_tunnel_port=$(cfg DB_PORT)

  rm -f "$TUNNEL_CTL"   # stale socket left by a tunnel that died
  echo "Opening SSH tunnel to Vault, MinIO and the database..."
  ssh -f -N -M -S "$TUNNEL_CTL" \
    -p "$ssh_port" \
    -o ExitOnForwardFailure=yes \
    -o StrictHostKeyChecking=yes \
    -L "$bind:$vault_port:localhost:$vault_port" \
    -L "$bind:$minio_port:localhost:$minio_port" \
    -L "127.0.0.1:$minio_port:localhost:$minio_port" \
    -L "$bind:$db_tunnel_port:$db_host:$db_remote_port" \
    -L "127.0.0.1:$db_tunnel_port:$db_host:$db_remote_port" \
    "$target_server"
  echo "Tunnel opened"
}

close_tunnel() {
  if [[ -S $TUNNEL_CTL ]]; then
    ssh -S "$TUNNEL_CTL" -O exit "$target_server" 2>/dev/null || true
    rm -f "$TUNNEL_CTL"
    echo "Tunnel closed"
  else
    echo "No tunnel control socket; nothing to close"
  fi
}

case $action in
  open) open_tunnel ;;
  close) close_tunnel ;;
  *) usage ;;
esac
