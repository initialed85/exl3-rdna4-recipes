# Upstream commits and patch files. This is the one place to bump them.
# Sourced by build_exllamav3.sh, install_tabby.sh and regen_patches.sh. Every value can be overridden from the
# environment, e.g. EXLLAMAV3_GIT_URL=/path/to/local/mirror setup/build_exllamav3.sh
# (TABBY_URL, without GIT, is the running server's address in the bench scripts; it isn't used here.)

# ExLlamaV3 dev at 7c6c5b1f (2026-12-19, v1.7.4 + 77 commits): includes upstream looped DFlash2 for Inkling 2 Mini
# (#713 / 6c559324), EXL3_DFLASH2_HOST_CB=1 default (2d8a9cd6, -244 MiB VRAM on Qwen4), PR #641 adaptive draft reach
# cut (dynamic_draft_tokens), QSA/DSA hot-token cache, SoloSpec & fused LoRA GEMM, gfx1201 quantizer speedups
# (#768-#772), loader VRAM-leak/accounting fixes, and NemoChonk / MXFP4 / WideResidual / NoPE sparse MQA kernels.
# Our patch is `git diff <commit> 53b2b117`: 6 atomic commits (feat/rdna4-on-upstream-dev), adding half-integer
# 1.5/2.5/3.5 bpw mul1 gfx12 WMMA multi-row GEMV and the Muse-Glimmer DFlash2 pre_scale raw-logits fix alongside
# gfx12 WMMA GEMV, 32-row GatedMLP, split-decode Q4W/tuning, and GPU-owner tests (dropped looped Inkling DFlash2,
# merged upstream in #713, and the old BlockSparseMLP LoRA/mock guards superseded upstream); see patches/README.md.
# The previous base is still available:
#   EXLLAMAV3_COMMIT=0662fac591992c6d5f11d041b1cf2136d62e536d EXLLAMAV3_PATCH=patches/previous/exllamav3-rdna4-0662fac.patch
EXLLAMAV3_GIT_URL=${EXLLAMAV3_GIT_URL:-https://github.com/turboderp-org/exllamav3}
EXLLAMAV3_COMMIT=${EXLLAMAV3_COMMIT:-7c6c5b1f0abbce20ef7ef2c33148d8914f3fdbaa}
EXLLAMAV3_PATCH=${EXLLAMAV3_PATCH:-patches/exllamav3-rdna4.patch}   # paths are relative to the repo root

# Optional: upstream PR #423 (DFlash2 rejection sampling, by @rafatxf), applied after the main patch. Off by default
# (patches/README.md). Only ported to the previous base so far: WITH_PR423=1 needs the two previous-base settings above.
WITH_PR423=${WITH_PR423:-0}
PR423_PATCH=${PR423_PATCH:-patches/previous/pr423-dflash2-rejection-sampling-0662fac.patch}

# TabbyAPI, main branch at 993867f (2026-12-19: sparse_kv_sysmem_layers, shared_chunk_size / prefill_cooldown,
# cache_salt, singleton tool parameter type arrays, native Xet transfers, exllamav3 >= 1.7.2). It accepts ROCm GPUs
# natively (since 2fd6cc7), so no patch. Set TABBY_PATCH to a file to apply one.
TABBY_GIT_URL=${TABBY_GIT_URL:-https://github.com/theroyallab/tabbyAPI}
TABBY_COMMIT=${TABBY_COMMIT:-993867f07e31d85599671e8bc3933ab3a0489fe5}
TABBY_PATCH=${TABBY_PATCH:-}

# PyTorch for ROCm. The wheels ship their own ROCm 7.2 libraries; the system ROCm (7.2 on Fedora 45) is only
# used to compile the exllamav3 extension.
TORCH_INDEX_URL=${TORCH_INDEX_URL:-https://download.pytorch.org/whl/rocm7.2}
