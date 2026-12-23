#!/bin/zsh
set -eu
cd "${0:A:h}"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export PYTHONDONTWRITEBYTECODE=1
export NUMBA_CACHE_DIR="${TMPDIR:-/tmp}/bmo-numba-$UID"
export MPLCONFIGDIR="${TMPDIR:-/tmp}/bmo-mpl-$UID"
if [[ ! -x .venv/bin/python ]]; then
  echo 'BMO Studio is not set up yet. Run ./setup.sh in this folder first.'
  exit 1
fi
exec .venv/bin/python studio.py "$@"
