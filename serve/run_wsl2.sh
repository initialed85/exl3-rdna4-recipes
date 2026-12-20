#!/bin/bash
# Start TabbyAPI on WSL2 (docs/wsl2.md): checks that Windows has memory to spare, then runs the usual launcher under a
# memory limit. Stop the server with serve/stop_tabby.sh, as on native Linux.
#
#   serve/run_wsl2.sh                  Qwen3.8-27B, 96k context
#   CTX=64k serve/run_wsl2.sh          CTX, BATCH and extra arguments work as in serve/run_tabby.sh
#   MODEL=inkling serve/run_wsl2.sh    Inkling 2 Mini (not yet tested on WSL2)
#
# Environment overrides:
#   WSL_MEM_MAX          the server's limit on RAM inside WSL, in GB (default: 6 for qwen38, 10 for inkling)
#   ALLOW_LOW_MEMORY=1   start even if Windows looks short of memory
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$ROOT/setup/wsl.sh"
die() { echo "run_wsl2.sh: $*" >&2; exit 1; }

[ -e /dev/dxg ] || die "/dev/dxg is missing; on native Linux use serve/run_tabby.sh"
case ${MODEL:-qwen38} in
    # The example config's 4 GB cache of recurrent states doesn't fit this limit; 1 GB does
    qwen38)  gb=${WSL_MEM_MAX:-6}; cmd=("$ROOT/serve/run_tabby.sh" --sysmem-recurrent-cache 1024 "$@") ;;
    inkling) gb=${WSL_MEM_MAX:-10}; cmd=("$ROOT/serve/run_tabby_inkling.sh" "$@") ;;
    *) die "MODEL must be qwen38 or inkling, not $MODEL" ;;
esac
[[ $gb =~ ^[1-9][0-9]*$ ]] || die "WSL_MEM_MAX should be a number of GB, not $gb"

# A second server would load the model again and could exhaust Windows' memory before it noticed the port is taken
if curl -fsS -m 3 http://127.0.0.1:8096/health >/dev/null 2>&1; then
    die "a server is already running on port 8096; stop it with serve/stop_tabby.sh"
fi

# Windows commits a GB of its own memory for every GB allocated on the GPU (up to 16), on top of the server's RAM
need=$(( 16 + gb )) limit='' free=''
read -r limit free < <(win_commit) || true
if [ -z "$free" ]; then
    echo "run_wsl2.sh: warning: couldn't ask Windows how much memory is free (needs about $need GB)" >&2
elif [ "$free" -lt "$need" ]; then
    echo "run_wsl2.sh: Windows has $free GB of its $limit GB memory limit free; this needs about $need GB." >&2
    echo "  Close other programs, run 'wsl --shutdown' in PowerShell, or enlarge the page file (docs/wsl2.md, Memory)." >&2
    [ "${ALLOW_LOW_MEMORY:-}" = 1 ] || die "stopped (ALLOW_LOW_MEMORY=1 starts anyway)"
fi

if can_cap; then
    exec systemd-run --user --scope --quiet -p MemoryMax="${gb}G" -p MemorySwapMax=2G -- "${cmd[@]}"
fi
echo "run_wsl2.sh: warning: no systemd user session, so the server runs without a memory limit" >&2
exec "${cmd[@]}"
