#!/bin/bash
# Inkling profile: Inkling 2 Mini EXL3 3.6 bpw with inco.ai's DFlash2 drafter and vision (serve/config.inkling.yml):
# 128k context, 4-bit cache, up to 3 requests at once. Download the weights first: setup/download_models.sh inkling.
#
#   serve/run_tabby_inkling.sh                   http://127.0.0.1:8096/v1; needs the card to itself
#   CTX=64k serve/run_tabby_inkling.sh           another context size (any CTX=<n>k, as with serve/run_tabby.sh)
#   BATCH=1 serve/run_tabby_inkling.sh           one request at a time
#   DRAFT=mtp serve/run_tabby_inkling.sh         the model's own MTP head instead of DFlash2 (slower, ~330 MiB less VRAM)
#   BATCH=1 CTX=64k, or DRAFT=mtp BATCH=1        what fits next to a light desktop (~1 GB of VRAM in use)
#   CHUNK=1024 RESERVE=512 RECURRENT_CACHE=1024  override chunk_size, autosplit_reserve or sysmem_recurrent_cache (used by WSL2)
#
# TabbyAPI ignores command-line settings when it is given --config, so settings live in the config file and this
# script refuses extra arguments. CTX, BATCH, DRAFT, CHUNK, RESERVE and RECURRENT_CACHE work by writing a copy of the
# config with those values to logs/. INKLING_CONFIG picks another config file (the container uses
# container/config.inkling.yml).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${INKLING_CONFIG:-$ROOT/serve/config.inkling.yml}
die() { echo "run_tabby_inkling.sh: $*" >&2; exit 1; }
if [ $# -gt 0 ]; then
    echo "run_tabby_inkling.sh: TabbyAPI ignores command-line settings with --config; edit $CONFIG (or set CTX / BATCH / DRAFT / CHUNK / RESERVE / RECURRENT_CACHE)" >&2
    exit 2
fi
[ -f "$CONFIG" ] || die "no config at $CONFIG"
# Absolute, because run_tabby.sh changes into the TabbyAPI checkout before TabbyAPI reads it
CONFIG=$(realpath "$CONFIG") || die "can't resolve $CONFIG"
edits=() tag=
if [ -n "${CTX:-}" ]; then
    k=${CTX%[kK]}
    [[ $k =~ ^[1-9][0-9]*$ ]] && [ "$k" -ge 4 ] || die "CTX should look like 64k or 128k, not $CTX"
    grep -q '^  max_seq_len: [0-9]*$' "$CONFIG" && grep -q '^  cache_size: [0-9]*$' "$CONFIG" ||
        die "$CONFIG has no max_seq_len / cache_size lines to change for CTX"
    # max_seq_len one 256-token page under cache_size, as in serve/run_tabby.sh
    edits+=(-e "s/^  max_seq_len: [0-9]*$/  max_seq_len: $((k * 1024 - 256))/" -e "s/^  cache_size: [0-9]*$/  cache_size: $((k * 1024))/")
    tag+=".${k}k"
fi
if [ -n "${BATCH:-}" ]; then
    [[ $BATCH =~ ^[1-9][0-9]*$ ]] || die "BATCH should be a number of requests, like 1 or 3, not $BATCH"
    grep -q '^  max_batch_size: [0-9]*$' "$CONFIG" || die "$CONFIG has no max_batch_size line to change for BATCH"
    edits+=(-e "s/^  max_batch_size: [0-9]*$/  max_batch_size: $BATCH/")
    tag+=".b$BATCH"
fi
case ${DRAFT:-} in
    '' | dflash2) ;;
    mtp)
        grep -q '^  draft_mode: model$' "$CONFIG" && grep -q '^  draft_num_tokens: [0-9]*$' "$CONFIG" ||
            die "$CONFIG has no draft_mode: model / draft_num_tokens lines to change for DRAFT=mtp"
        # 5 draft tokens with rows capped at 16 (faster solo and batched than 2 uncapped; draft_model_dir / _name unused)
        edits+=(-e "s/^  draft_mode: model$/  draft_mode: mtp/" -e "s/^  draft_num_tokens: [0-9]*$/  draft_num_tokens: 5/"
                -e "s/^  draft_max_rows: [0-9]*$/  draft_max_rows: 16/")
        tag+=".mtp" ;;
    *) die "DRAFT should be mtp (or dflash2, the default), not $DRAFT" ;;
esac
if [ -n "${CHUNK:-}" ]; then
    [[ $CHUNK =~ ^[1-9][0-9]*$ ]] || die "CHUNK should be a positive token count like 1024 or 2048, not $CHUNK"
    grep -q '^  chunk_size: [0-9]*$' "$CONFIG" || die "$CONFIG has no chunk_size line to change for CHUNK"
    edits+=(-e "s/^  chunk_size: [0-9]*$/  chunk_size: $CHUNK/")
    tag+=".c$CHUNK"
fi
if [ -n "${RESERVE:-}" ]; then
    [[ $RESERVE =~ ^[0-9]+$ ]] || die "RESERVE should be MiB like 512 or 768, not $RESERVE"
    grep -q '^  autosplit_reserve: \[[0-9]*\]$' "$CONFIG" || die "$CONFIG has no autosplit_reserve line to change for RESERVE"
    edits+=(-e "s/^  autosplit_reserve: \[[0-9]*\]$/  autosplit_reserve: [$RESERVE]/")
    tag+=".r$RESERVE"
fi
if [ -n "${RECURRENT_CACHE:-}" ]; then
    [[ $RECURRENT_CACHE =~ ^[0-9]+$ ]] || die "RECURRENT_CACHE should be MiB like 1024 or 4096, not $RECURRENT_CACHE"
    grep -q '^  sysmem_recurrent_cache: [0-9]*$' "$CONFIG" || die "$CONFIG has no sysmem_recurrent_cache line to change for RECURRENT_CACHE"
    edits+=(-e "s/^  sysmem_recurrent_cache: [0-9]*$/  sysmem_recurrent_cache: $RECURRENT_CACHE/")
    tag+=".rc$RECURRENT_CACHE"
fi
if [ ${#edits[@]} -gt 0 ]; then
    mkdir -p "$ROOT/logs" || exit 1
    # A file of its own per launch, so two launches never read each other's half-written copy
    out=$(mktemp "$ROOT/logs/config.inkling$tag.XXXXXX.yml") || exit 1
    sed "${edits[@]}" "$CONFIG" > "$out" || exit 1
    CONFIG=$out
    echo "run_tabby_inkling.sh: ${CTX:+context $CTX }${BATCH:+batch $BATCH }${DRAFT:+draft $DRAFT }${CHUNK:+chunk $CHUNK }${RESERVE:+reserve $RESERVE }${RECURRENT_CACHE:+recurrent_cache $RECURRENT_CACHE }($CONFIG)"
fi
unset CTX BATCH DRAFT CHUNK RESERVE RECURRENT_CACHE    # run_tabby.sh would turn CTX into command-line settings, which --config makes TabbyAPI ignore
exec "$ROOT/serve/run_tabby.sh" --config "$CONFIG"
