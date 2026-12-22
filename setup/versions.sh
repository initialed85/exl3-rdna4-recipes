# Upstream commits and patch files. This is the one place to bump them.
# Sourced by build_exllamav3.sh, install_tabby.sh and regen_patches.sh. Every value can be overridden from the
# environment, e.g. EXLLAMAV3_GIT_URL=/path/to/local/mirror setup/build_exllamav3.sh
# (TABBY_URL, without GIT, is the running server's address in the bench scripts; it isn't used here.)

# ExLlamaV3 v1.7.5 at 603c31c4 (2026-12-20): includes NemoChonk-Nano-95B-A7B (WideResidual, Gated DeltaProduct,
# NoPE Sparse MQA, Latent Shortcut MoE, Pixtral Vision), DFlash2 host codebooks, PR #641 adaptive draft reach cut,
# looped DFlash2 (#713), QSA/DSA hot-token cache, and ROCm/gfx1201 support.
# Our patch is `git diff <commit> ba2aaf4c`: 28 atomic commits (feat/rdna4-v175-neon-turbo), plus feature 0029 (dense quantized K/V in the mapped sysmem arena, 4x131k Glimmer35),
# combining the 5-commit
# RDNA4 base (split-decode Q4W/tuning, gfx12 WMMA multi-row GEMV including half-integer 1.5/2.5/3.5 bpw, 32-row
# GatedMLP, GPU-owner tests) with 23 RDNA4 + Zen 5 AVX-512 performance and hardening commits (shortcut CPU-split
# early issue, fused WideResidual site/collect+RMSNorm, fused DS3 routing, 128x64 GDP direct scan, wave32 coop MoE,
# single-launch fused-had GEMV, AVX-512 VBMI wide MoE + NT StagePool + act=6 streamed prefill, heterogeneous split
# balancing, NemoChonk DFlash2 block_readout/no_rope support, and full Phase 0/5 safety hardening); see patches/README.md.
# Previous bases are still available:
#   EXLLAMAV3_COMMIT=7c6c5b1f0abbce20ef7ef2c33148d8914f3fdbaa EXLLAMAV3_PATCH=patches/previous/exllamav3-rdna4-7c6c5b1f.patch
#   EXLLAMAV3_COMMIT=0662fac591992c6d5f11d041b1cf2136d62e536d EXLLAMAV3_PATCH=patches/previous/exllamav3-rdna4-0662fac.patch
EXLLAMAV3_GIT_URL=${EXLLAMAV3_GIT_URL:-https://github.com/initialed85/exllamav3}
EXLLAMAV3_COMMIT=${EXLLAMAV3_COMMIT:-603c31c4bc6c209b9893dbdfcbaebba8753c3807}
EXLLAMAV3_PATCH=${EXLLAMAV3_PATCH:-patches/exllamav3-rdna4.patch}   # paths are relative to the repo root

# Optional: upstream PR #423 (DFlash2 rejection sampling, by @rafatxf), applied after the main patch. Off by default
# (patches/README.md). Only ported to the 0662fac base so far: WITH_PR423=1 needs the 0662fac settings above.
WITH_PR423=${WITH_PR423:-0}
PR423_PATCH=${PR423_PATCH:-patches/previous/pr423-dflash2-rejection-sampling-0662fac.patch}

# TabbyAPI, main branch at d6c644d (2026-12-20: exllamav3 >= 1.7.5, Muse Glimmer commentary recipient parser,
# dynamic_draft / draft_confidence / sparse_draft_head, sparse_kv_sysmem_layers, shared_chunk_size / prefill_cooldown,
# cache_salt, native Xet transfers). It accepts ROCm GPUs natively (since 2fd6cc7), so no patch. Set TABBY_PATCH to a
# file to apply one.
TABBY_GIT_URL=${TABBY_GIT_URL:-https://github.com/theroyallab/tabbyAPI}
TABBY_COMMIT=${TABBY_COMMIT:-d6c644d4db3b53fee10506fa2912d9f2629e9b77}
TABBY_PATCH=${TABBY_PATCH:-}

# PyTorch for ROCm. The wheels ship their own ROCm 7.2 libraries; the system ROCm (7.2 on Fedora 45) is only
# used to compile the exllamav3 extension.
TORCH_INDEX_URL=${TORCH_INDEX_URL:-https://download.pytorch.org/whl/rocm7.2}
