#!/usr/bin/env bash
set -eo pipefail

_kill() { qs kill -c bar &>/dev/null || true; }

case $1 in
--kill) _kill ;;
--start) _kill && qs -c bar -n -d &>/dev/null ;;
esac
