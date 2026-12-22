# Patches

All current patches target ExLlamaV3 `603c31c4` (`v1.7.5`, 2026-12-20).
TabbyAPI needs no patch because it accepts ROCm GPUs natively since `2fd6cc7` (this recipe pins `d6c644d`).

| File | Applied by `setup/build_exllamav3.sh` | Contents |
|---|---|---|
| `exllamav3-rdna4.patch` | Always | Full combined diff: `git diff 603c31c4 6329d38f` (60 files). |
| `features/*.patch` | No | Same changes split into 29 atomic commits for reading and review. |
| `previous/exllamav3-rdna4-7c6c5b1f.patch` | Only if you select the `7c6c5b1f` base (`setup/versions.sh`) | Unchanged 6-commit patch for the previous `7c6c5b1f` base. |
| `previous/exllamav3-rdna4-0662fac.patch` | Only if you select the `0662fac` base (`setup/versions.sh`) | Unchanged patch for the older `0662fac` base. |
| `previous/pr423-dflash2-rejection-sampling-0662fac.patch` | Only with `WITH_PR423=1` on the `0662fac` base | Open upstream PR #423 by Rafa ([@rafatxf](https://github.com/rafatxf)), including review fixes. |

`feat/rdna4-v175-neon-turbo` (tip `6329d38f`, pushed to `initialed85/exllamav3`) is our verified branch on `v1.7.5` (`603c31c4`). The combined patch is the validated artifact that `setup/build_exllamav3.sh` compiles. The 29 files in `features/` are `git format-patch` output from `603c31c4..6329d38f`; applying `exllamav3-rdna4.patch` with `git apply` or all 29 patches in order with `git am` on `603c31c4` yields the byte-identical tree (`cdb4b03f`).

## Commit breakdown

See [the kernel summary](https://github.com/turboderp-org/exllamav3/issues/666) for RDNA4 background,
[NemoChonk measurements](../notes/measurements.md#nemochonk-nano-95b-a7b-2026-12-21) for the `v1.7.5` roofline campaign,
and [RDNA4 WMMA comparison](../notes/measurements.md#rdna4-wmma-comparison) for Qwen4 and Muse-Glimmer A/B baselines.

Qwen4 and NemoChonk default to `EXL3_DEC_Q4W=0` (QSA / NoPE Sparse MQA); Qwen3.8 and Inkling use Q4W for GQA.
To isolate a regression, [retry with upstream kernel settings](../docs/troubleshooting.md#gpu-hangs-and-wrong-output).

### Core RDNA4 base (`0001`–`0005`, `1bec38bf`)

1. `0001` (`73bab53e`): split-decode attention tuning on upstream's dense `(query, head)` layout (`EXL3_DEC_*`, Q4W kernel `EXL3_DEC_Q4W=1`, single-stage shared-memory fallback, single-split `FINAL` cache keying, `test_paged_decode_layout.py`, `doc/env_vars.md`).
2. `0002` (`7a02dc43`): `gfx12` WMMA multi-row GEMV for 2–32 rows (`EXL3_GEMV_WMMA=1`, two M tiles up to 32 rows, sliced QKV/GDN dispatch).
3. `0003` (`2fa391dd`): half-integer bitrates (`1.5/2.5/3.5 bpw mul1`) in `gfx12` WMMA multi-row GEMV (`3.30×` verify speedup on Muse-Glimmer `3.5 bpw`).
4. `0004` (`c8df2e42`): `GatedMLP` as a captured graph up to 32 rows (`EXL3_BC_MLP_MAX_ROWS`), output-dtype graph keying (`fp16`/`fp32`), and per-projection fusability guards.
5. `0005` (`1bec38bf`): GPU-owner validation suites (`test_gemv32.py` and `test_greedy_equal.py`).

*(Dropped in `v1.7.5`: Muse-Glimmer DFlash2 `pre_scale` raw-logits fix landed upstream in `v1.7.5`.)*

### Launch fusion, shortcut MoE & DS3 routing (`0006`–`0013`, `118c7d3c` + `929c7d19`)

6. `0006` (`c7f54c0c`): shortcut MoE — issue the CPU-split job before the block's mixer so CPU DDR5 traffic overlaps GPU attention/DeltaProduct.
7. `0007` (`255886ef`): `WideResidual` fused site kernel (deferred write + reads + RMSNorm in one launch).
8. `0008` (`d0248ced`): fold ROCm flag kernels into CPU MoE split issue and collect launches.
9. `0009` (`6a7a240c`): fold `WideResidual` MoE shared-expert add into deferred write.
10. `0010`–`0012` (`0a28d8e3`, `997f1b30`, `118c7d3c`): fixed-order fp32 DS3 routing projection + single-launch fused single-group DS3 routing for `1` and `2–8` rows.
11. `0013` (`929c7d19`): Phase 0 hardening — exception-safe CPU-split ring handles, real elapsed-time deadlines & ring poisoning, `fuse_in` residual ordering, `WideResidual` flush guards, CUDA `RGEMV_ROWS_MAX` compile safety, stream-isolated routing counters/workspaces, graph-capture rejection, and 64-bit host/GPU atomic width alignment.

### Roofline GPU/CPU kernels, DFlash2 & Phase 5 hardening (`0014`–`0028`, `ba2aaf4c`)

12. `0014` (`e4b16912`): NemoChonk DFlash2 (`no_rope_layers`, `WideResidual` `tap_mode="block_readout"`, `block_window`) and CPU MoE hot-poll.
13. `0015` (`3c0a5c9f`): Zen 5 AVX-512 VBMI wide `m<=8` MoE microkernel (`57.2 GB/s` = `98.6%` DDR5 roof), vectorized `clamped_relu2`, persistent NT `StagePool`, and `act=6` fused streamed prefill (`3.60×` faster prefill vs stock `v1.7.5`).
14. `0016` (`7c9e3b2c`): global-greedy heterogeneous per-layer GPU/CPU split (`EXL3_MOE_SPLIT_BALANCE=1`).
15. `0017` (`ae1e9cfd`): fused `ext.clamped_relu2_mul` for `rows > 1` on shared/dense MLPs.
16. `0018` (`bb4a45ea`): expand `exl3_rocm_moe_decode` to `S <= 256` and add native RDNA wave32 tiles to `exl3_moe_coop` (`565.5 GB/s` on Qwen4).
17. `0019` & `0021` (`80b48d7d`, `42a0d262`): specialized `scan_body_128x64<V_SPLIT=4, SUBK_64=8>` + direct `conv_raw` read / last-step write for Gated DeltaProduct (`2.81×` faster, `-32` to `-64` launches/step).
18. `0020` (`db2b7738`): vectorized `uint4`+`fdot2` fp32 routing and standalone `BC_Attention` QK-RMSNorm for NoPE layers (`1.57×`).
19. `0022` & `0024` (`ad43bf27`, `13991432`): single-launch fused-Hadamard GEMV (`-156` launches/step, split-K divisibility aligned for exact row-tile invariance), `vec4` `hgemm_narrow` (`2.22×`), `bs1` coop MoE, and 32-warp DFlash2 selector walk (`1.39×`).
20. `0023` (`f3ae1766`): fuse `routed_latent_norm` RMSNorm into `moe_split_collect_add_norm_flags` (`-28` launches/step; `660` total steady-state launches/iter).
21. `0025`–`0028` (`348968fc`, `5878ba81`, `31dcefe7`, `ba2aaf4c`): Phase 5 hardening — packed 64-bit `(gen, nt)` atomic `StagePool`, separate `__shared__ float s_inv` + bit-exact `norm.cu` parity (`144/144` multi-row `torch.equal`), transactional prefill & stage ring, abort-gated flag publishes + CAS-max monotonic poison + CUDA-memops watchdog through `shutdown()` GPU stream drainage, single-expert `act=6` fallback, GDP direct-scan slot validation, unified/sanitized stats JSON loader, DS3 graph-capture fallback, and full-`iterate()` hot-poll cleanup.

22. `0029` (`6329d38f`): allow dense quantized K/V cache layers (`CacheLayer_quant`) to allocate their K/V tensors in the mapped pinned sysmem arena (`alloc_sysmem_views`), freeing VRAM for 4 active x 131,072-token Glimmer35 slots on 16 GB (host-KV decode is slower at full depth; the sysmem parking tier is unchanged).

All fixes from the independent adversarial reviews ([`notes/reviews.md`](../notes/reviews.md)) are folded into these 28 commits, plus feature 0029 below.

## Porting history

Earlier bases are in this repo's git history: `7c6c5b1f` (`v1.7.4` + 77) before 2026-12-21, `889cdeb9` (v1.7.1 + 29) before 2026-12-20, `e900f844` (v1.7.1 + 10) before 2026-12-09, `ee128030` (v1.7.0 plus 15 commits) before 2026-12-08, `ba40190` (v1.6.9 plus 12 commits) before 2026-12-06, `b053208` (v1.6.9 plus one commit) before 2026-12-04, v1.6.7 (`8c593e4`) before 2026-12-03, v1.6.6 (`bd1f519`) before 2026-11-17, v1.6.5 (`cdc785d`) before 2026-11-02, and `dev` `0f685aa` (v1.6.1 plus two days) before 2026-10-27.

- **603c31c4 (`v1.7.5`, 2026-12-21).** Ported the 5-commit RDNA4 base onto `v1.7.5` (`603c31c4`, dropping the Muse-Glimmer `pre_scale` patch merged upstream) and layered 23 RDNA4 + Zen 5 AVX-512 optimization, NemoChonk DFlash2, and safety-hardening commits (`ba2aaf4c`), bumping TabbyAPI to `d6c644d`. Verified `git apply` and `git am` reproduce `ba2aaf4c` byte-for-byte (`2bc52258`); `721 passed, 120 skipped, 0 failed` across targeted audit/regression suites (`1,161 passed` across full unit/kernel suites); `144/144` bit-exact multi-row fused RMSNorm (`torch.equal` vs `ext.rms_norm`); `test_gemv32.py` 100% PASS; `14/14` shared CUDA/HIP files preprocess cleanly without `USE_ROCM`; large-chunk prefill PPL/KL clean (`chunk=2048` −0.156% PPL / KL `0.00395`, `chunk=4096` +0.121% PPL / KL `0.00411`); live TabbyAPI NemoChonk `103–129 tok/s` solo / `139.6 tok/s` 2-slot at `256k` (`118–120` solo / `142–150` 2-slot at `128k SPLIT=352`) and `2,682 tok/s` `NO_DRAFT` `chunk=8192` prefill (`1,730–1,918` at `chunk=2048`), plus bonus speedups on Qwen4 (`+13.5%` bs1, `+7.2%` 16k prefill) and Muse-Glimmer (`+5.5%` bs1, `+23.1%` 4k prefill); dual independent **`SHIP`** sign-off from Astra 6.3 and Fable 5.2 ([`notes/measurements.md`](../notes/measurements.md#nemochonk-nano-95b-a7b-2026-12-21)).

- **7c6c5b1f (2026-12-20).** Ported onto `7c6c5b1f` (`dev`, `v1.7.4` + 77 commits: upstream [#713](https://github.com/turboderp-org/exllamav3/pull/713) looped DFlash2 for Inkling, `2d8a9cd6` `EXL3_DFLASH2_HOST_CB=1` default, [#641](https://github.com/turboderp-org/exllamav3/pull/641) adaptive draft reach cut, QSA/DSA hot-token cache, SoloSpec & fused LoRA GEMM, gfx1201 quantizer speedups, loader VRAM accounting fixes, and NemoChonk/MXFP4/NoPE sparse MQA kernels) and bumped TabbyAPI to `993867f`. Dropped looped Inkling DFlash2 (now upstream in `#713`) and the old `BlockSparseMLP` LoRA/mock guards (superseded by upstream `79dfacab`–`b4a5972f`), consolidating the remaining stack plus two new commits (`0003` half-integer `1.5/2.5/3.5 bpw mul1` WMMA GEMV and `0005` DFlash2 `pre_scale` raw-logits fix) into 6 clean atomic commits (`53b2b117`). Verified `git apply` and `git am` reproduce `53b2b117` byte-for-byte (`0`-byte diff, identical tree SHA); pytest `401 passed, 1 skipped` (4 upstream-pre-existing failures reproduced identically on unpatched `7c6c5b1f`); bit-exact `test_gemv32.py` (all 11 integer projections, rows `1..32`, up to `4.33×` WMMA vs fallback), `test_half_wmma.py` (all 5 half-integer 3.5 bpw projections, up to `4.37×`), and `EXL3_DFLASH2_HOST_CB=1` vs `0` (`walk_eq=True`, `-244 MiB` VRAM on Qwen4); live TabbyAPI `993867f` Qwen4 256k check at `179.9 tok/s` default `high` (`134.5 tok/s` `medium`, `15.04 s` ready, `14,170.5 MiB` VRAM) ([`notes/measurements.md`](../notes/measurements.md#7c6c5b1f-since-2026-12-20)).

- **0f685aa to v1.6.5 (2026-10-27).** Needed one manual edit in `0004`. Upstream `f0dd8f6` replaced per-row gate/up buffers in `BC_GatedMLP` with views of shared statics (`slot_pair_view`), matching what `0004` had done. We kept upstream's implementation and raised its limit from `MAX_BSZN` (8) to `MLP_MAX_ROWS` (32) with our stricter scratch-size check in the constructor (`0004`'s commit message still describes the views as its own change). The other 14 commits applied cleanly.
- **v1.6.6 (2026-11-02) and v1.6.7 (2026-11-17).** All 15 commits applied without changes.
- **b053208 (2026-12-03).** Needed manual edits in `0012`, `0014`, and `0015`. Upstream added per-query decode kernels for Inkling 2's relative-bias attention (`_paged_attn_decode_split_kernel_pq` and its combine kernel) alongside the plain split-decode kernel. We kept upstream's kernels for the per-query path; only the plain path selects our kernel by cache bits (Q4W for 4-bit caches), and the single-stage fallback (`0014`) wraps whichever split kernel was chosen. Upstream also moved split decode and its combine kernel to base-2 logarithms (`f49e6143`, `exp2` with the scale multiplied by `log2(e)`), so `0012`'s Q4W kernel now does the same, and its partial maxima feed upstream's combine kernel. An initial draft missed the base-2 change and picked the split kernel before cache bits were known; code review caught both, and the kernel tests pass with the recipe's settings ([`notes/measurements.md`](../notes/measurements.md#b053208-2026-12-03-to-2026-12-04)). The launch pick (`0015`) is also keyed on the chosen kernel name and per-query extents so the two paths never share a cached pick. The other 12 commits applied unchanged.

- **889cdeb9 (2026-12-09).** Ported onto `889cdeb9` (`dev`, v1.7.1 + 29 commits: upstream `7aba3edf` resolving `#706` via `EXL3_MOE_SHARED_STREAM=auto`, `069598ed` ROCm `hd_pad=256` attention tuning, `ace41b25` C++ GDN rewind jobs, `e7a7bf42` autotuner, `d5bac3c6` Triton FP fusion guard, `#705`/`#710` `cache_salt`). Dropped our old `0014` (`EXL3_MOE_SHARED_STREAM=0` default) and removed the env override from `setup/env.sh`; resolved a 5-line context conflict in `dflash.py` (`0008`, matching upstream TP `attached = self.attached_model()`) and added `0014` (`b94aac9e`, guarding optional `bc_sh_exp` / `shared_experts` on upstream's mock test layers). Verified `git apply` and `git am` reproduce `rdna4-889cdeb9` byte-for-byte, `674 passed, 13 skipped` across unit/kernel tests (including all 16 `test_shared_expert_schedule.py` tests), plus live TabbyAPI checks across Qwen4 256k, Inkling 128k, and Qwen3.8 64k ([`notes/measurements.md`](../notes/measurements.md#889cdeb9-2026-12-09-to-2026-12-20)).

- **e900f844 (2026-12-08).** Ported onto `e900f844` (v1.7.1 plus 10 commits on `dev`), dropping `0017` (merged upstream in `#686`/`d3417c97`, resolving `#665`), folding the 4 WMMA commits into `0013` with sliced `n_stride_list`/`had_src_list` support alongside upstream's `1aa6b900`/`e900f844` ROCm kernels, resolving `mlp.py`'s `_forward_chunk` move in `0001`/`0004`, and adding `0014` (`EXL3_MOE_SHARED_STREAM=0` default on ROCm). Verified `git apply --check` on clean `e900f844`, `559 passed, 13 skipped` across `tests/kernels/moe/`, `test_gated_residual.py`, `test_paged_decode_layout.py`, and `test_dflash2_looped.py`, plus full Qwen4-35B-A3B A/B and vision checks ([`notes/measurements.md`](../notes/measurements.md#e900f844-2026-12-08-to-2026-12-09)).

- **ee128030 (2026-12-06).** All 17 commits applied cleanly onto `ee128030` (v1.7.0 plus 15 commits on `dev`) with zero conflicts. Three files were touched by both upstream (`ba40190..ee128030`) and our series, all in orthogonal sections:
  - `exl3_gemm.cu`: upstream's multi-row FP32 streaming GEMV (`91c1a47`) is inside `#if !defined(USE_ROCM)`, while our `exl3_gemv_max_m()` dispatch is inside `#if defined(USE_ROCM)`.
  - `bc_attn.py`: upstream's `QSA: Wire graphs for bsz>1` (`38eee31`) updates the `regime == 1` QSA builder (which keeps upstream's `_SPLIT_WARPS`/`_SPLIT_STAGES`, so `EXL3_DEC_*` and `0014` do not apply to QSA), while our `0012`/`0014` stay in the plain GQA split-decode builder.
  - `sparse_head.py`: upstream's int8 quantization (`91c1a47`, default `EXL3_SPARSE_HEAD_INT8=1`, active on ROCm via `bindings_hip.cpp` for MTP sparse heads) updates `argmax` / `update`, while our `0016` adds `head_softcap` to `_transform` and `topk` (which still read fp16 `_logits`).
  - Behavioral interaction (no file overlap): `80176f0` (`blocksparse_mlp.cpp`) scopes `sh_coop` to `num_tokens == 1`, so Qwen4's shared experts at `num_tokens > 1` now flow through the graphed `BC_GatedMLP` (`0004`/`0008`, up to 32 rows); exercised by our Qwen4 coding, prose, vision, tool-call, and needle runs.
  Verified `git apply` of `exllamav3-rdna4.patch` and `git am` of all 17 files in `features/` both reproduce `rdna4-ee128030` (`fb3f22ef`) byte-for-byte, and the rebuilt `gfx1201` extension passed all kernel, greedy parity (Qwen3.8), PPL, and Qwen4/Qwen3.8/Inkling API checks ([`notes/measurements.md`](../notes/measurements.md#ee128030-2026-12-06)).

- **ba40190 (2026-12-04).** Needed one manual edit, in `0004`; the other 15 commits applied unchanged. Upstream #653 and its follow-ups (`c1eaef8`, `d377683`, `8aa9fe8`) fixed the ROCm load failure that our 32-row statics had also avoided on `b053208`: `MAX_BSZN` is now 32 on every backend, in both `mlp.h` and `modules/mlp.py` (which `block_sparse_mlp.py` imports), and the `GatedMLP` BC path is taken up to `DECODE_MAX_BSZ` rows (8 on ROCm). `0004` conflicted on that one condition. We kept upstream's `MAX_BSZN = 32` and gate on `_bc_mlp_max_rows` (default `MLP_MAX_ROWS` = 32, lowered by `EXL3_BC_MLP_MAX_ROWS`), so ROCm still graphs 9 to 32 rows. `MLP_MAX_ROWS` stays its own define: it sizes only `BC_GatedMLP`'s statics and its graph table (`[2][MLP_MAX_ROWS]` after `0008`). `0004`'s commit message and comments now describe the new upstream state, and `0007`'s doc says `8` matches upstream's ROCm limit instead of "the previous limit".

  Checked without conflicts:
  - `ed6cade` (fused activation + Hadamard + INT8 quant into `down_proj`, `can_int8_prefill()`) lives in the eager branch of `GatedMLP.forward`. `0009` sends non-fusable forwards (LoRA, `capture`, `capture_sens`, `quant_preserve`, `ovr`, `reconstruct`, scales, softcap, padded-output trim) to that same branch, where upstream's INT8 path makes its own checks (LoRA, `qmap` capture, `ovr`, `reconstruct`) and applies trim, scales and softcap itself. The ROCm extension has no INT8 prefill (`HAS_INT8_PREFILL` is CUDA only, and `INT8_PREFILL_MODE` is 0 on ROCm, also after `ba40190` turned it on by default for CUDA), so ROCm always takes the `act` plus `down_lin.forward` branch.
  - `7448336`, `7ffedbd`, `fcb38c3`, `ba40190` (new GEMM/GEMV shapes, autotune buckets up to 128 rows, INT8 hgemm, per-kernel shared-memory limit tracking): our `exl3_gemm.cu` change is only the RDNA GEMV dispatch bound (`size_m <= exl3_gemv_max_m()`, up to 32 with `EXL3_GEMV_WMMA` on gfx12), which runs and returns before the cooperative kernel, its autotune and `CoopKernelAutotuner::raise_smem_limit`. Our WMMA GEMV launches plainly with its own LDS budget and sets no function attributes. It decodes through `dq_dispatch`, whose signature and output are unchanged; the K = 5, 6 unpack rewrite is in `DqLaneMeta` / `dq_dispatch_pre`, which the ROCm kernels don't use.
  - `3843db6` (Qwen4 and Qwen4-MoE): built from existing modules (`Attention` with the QSA indexer, `GatedDeltaNet`, `BlockSparseMLP` with a `GatedMLP` shared expert, dense `GatedMLP`, `Qwen4ExpMTPModel`). Dense Qwen4 `GatedMLP` layers take `0004`/`0008`/`0009`. The MoE shared expert runs its `BC_GatedMLP` from inside `BC_BlockSparseMLP`, at most `DECODE_MAX_BSZ` rows into a contiguous fp32 slice of `(1, MAX_BSZN, H)`, as on `b053208`; `0008` replays its fp32 graphs there. QSA-armed attention uses upstream's `qsa_triton.py` kernels; only the plain split-decode path picks up `EXL3_DEC_*` and `EXL3_DEC_Q4W` (`0012`). `qsa_triton.py` still imports `combine_subtiles`, `_qc_load_kt`, `_qc_load_v`, `_rot_h32`, `_get_h32` and `_get_dummy_f32` from `triton_paged.py`, which `0012` to `0015` keep. `0016` remaps DFlash2 tap ids only for targets with `loop_layer_map` (Inkling 2), so Qwen4 drafters keep the plain layer mapping; `0017` changes which state those taps export on Qwen4's `GatedResidual` blocks.

  Council follow-ups (2026-12-04), folded into `0004` and `0009`:
  - `0004`: `GatedMLP.forward` takes the BC graph only when the output dtype is fp16 or fp32. An explicit `out_dtype=torch.bfloat16` at 1 to 32 rows used to reach the graph's dtype check (`TORCH_CHECK` in `mlp.cpp`, added by `0008`); it now runs eagerly and casts. `mlp.h` asserts `MLP_MAX_ROWS >= MAX_BSZN` at compile time, because a fused MoE layer runs its shared experts through their `BC_GatedMLP` at up to `MAX_BSZN` rows. An empty `EXL3_BC_MLP_MAX_ROWS` now means the default instead of a `ValueError` at import. The `MAX_BSZN` comments say it sizes the MoE paths (gated on `DECODE_MAX_BSZ`), and `mlp.py` drops its unused `DECODE_MAX_BSZ` import.
  - `0009`: `BlockSparseMLP` checks `GatedMLP.is_fusable()` on the shared experts and `_fusable()` on the shared gate on every forward. When either fails (LoRA or a per-projection control on them), both the one-call routed path and `run_bszN` step aside and the layer takes the unfused path at any batch size; the Torch/C++ branch now catches every forward that is not eligible for `run_bszN`, not just those at `f_threshold` rows or more, so this case can't reach `assert bszn_eligible`. A shared expert whose `down` projection is padded past the hidden width no longer arms the fused shared path at load, so it runs eagerly instead of failing the output-size `TORCH_CHECK` in `mlp.cpp` mid-decode. Forwards without adapters or controls take the same paths as before.

  Checked on 2026-12-04 without the GPU: `git am` of all 16 feature patches and `git apply` of the combined patch on `ba40190` both reproduce `rdna4-ba401909` exactly, and every changed Python file compiles (`py_compile`). The same holds after the council follow-ups, and a CPU-only test with a stubbed extension covers their dispatch: fp16/fp32/bf16 outputs at 1 to 33 rows, `is_fusable()`, `EXL3_BC_MLP_MAX_ROWS` parsing, and `BlockSparseMLP` routing with clean or LoRA'd shared experts below and above `f_threshold`. The HIP extension was then rebuilt on this base and passed the kernel, greedy, PPL and API checks in [`notes/measurements.md`](../notes/measurements.md#ba40190-2026-12-04-to-2026-12-06). With `0017` added (including final-layer `prefill_ls` export), `git am` of all 17 feature patches and `git apply` of the combined patch on `ba40190` again both give the tree of `rdna4-ba401909` at `3af17edc`.

## Merged upstream or dropped since the previous base

Since `0f685aa`, upstream includes our DeltaNet scan optimization (each thread holds its slice of recurrent state in registers across tokens of a pass, cutting 8-token verify DeltaNet time by a fifth) and our Mamba2 replay launch fix. We filed them as issues ([#505](https://github.com/turboderp-org/exllamav3/issues/505), [#506](https://github.com/turboderp-org/exllamav3/issues/506)), and turboderp merged both the same day with the same kernel code. On the `9cc3bd1` base those were `0016` to `0018` (preserved in git history at `61ed7e2`).

Removed from the patch relative to `previous/exllamav3-rdna4-0662fac.patch`:

- **DeltaNet accepted-input replay (`EXL3_GDN_REPLAY`) and its test.** Replaced by upstream's always-on v1.6.1 replay, which has our register-scan speed since `0f685aa`. `EXL3_GDN_REPLAY` is ignored on the current base.
- **HIP graph re-instantiation (`EXL3_GRAPH_REINST`).** Upstream turns graphs off on ROCm by default, so this is unused unless you build the previous base.
- **Opt-in `EXL3_DRAFT_ROW_BUDGET` and DFlash2 short-draft row pruning.** Off by default and slower; clashed with upstream's hybrid draft mode.
- **Backport of turboderp's `96838c9` (graphs off on ROCm).** Already part of upstream.

## Previous base

The previous release of this recipe targeted `0662fac`, and its patch stays in `previous/`. Select it with:

```bash
EXLLAMAV3_COMMIT=0662fac591992c6d5f11d041b1cf2136d62e536d \
EXLLAMAV3_PATCH=patches/previous/exllamav3-rdna4-0662fac.patch \
RESET=1 setup/build_exllamav3.sh
```

Its 19 per-commit patches are in git history prior to 2026-10-12.

## PR #423 (optional, off by default, previous base only)

[turboderp-org/exllamav3#423](https://github.com/turboderp-org/exllamav3/pull/423) by Rafa ([@rafatxf](https://github.com/rafatxf)) adds speculative rejection sampling to DFlash2 for stochastic samplers. Without it, a sampled request verifies DFlash2's greedy draft by sampling the target and accepting exact matches. With it, the draft path is sampled and accepted with probability `min(1, p/q)`, preserving the target distribution. Greedy requests and other samplers keep the old path, and `EXL3_DFLASH_SPEC=0` disables it at runtime.

The patch contains the PR's two upstream commits (`eef016b` and `ffd18f5`) rebased onto `rdna4-dev-batch-nographs` with Rafa kept as author. The PR was still open on 2026-10-07, and all README numbers were measured without it.

Rebasing the first commit onto the batching series took one code adjustment. In `DFlash2Model.sample_from_state`, the batching series already slices state and logits to the path rows (and prunes them to `dflash2_rows` for short drafts), so the PR's sampled branch passes `path_state` and `logits` to `walk_sample` instead of slicing `state[:, 1:]` and `logits[:, 1:]` a second time. Two textual conflicts were resolved by keeping both sides: docs (our row-budget entry and the PR's two entries under `## Speculative decoding`) and generator draft parameters (our `dflash2_rows`, then the PR's sampling setup). All other changed lines match the upstream commit, and the second commit applied cleanly.

Our review of the first commit caught four issues, all fixed by Rafa in the second commit (see the PR thread and [`notes/reviews.md`](../notes/reviews.md)):

- Speculative verify skipped job-level token masks (`min_new_tokens`, banned-string continuations), letting a stop token end generation early.
- `probs()` kept exactly `k` tokens on top-k ties, while the fused sampler keeps all tied tokens.
- The sampled DFlash2 path omitted `draft_conf`, silently disabling confidence calibration (it now avoids speculative sampling when the calibrator is on).
- Extra device-to-host syncs on the hot path.

GPU checks on 2026-10-07 (both commits on the batching series, `EXL3_DFLASH_SPEC=1` vs `0` on the same build): all 22 PR GPU tests passed, `min_tokens = 64` held, greedy output stayed identical, and six sampled prose requests capped at 500 tokens (temperature 0.8, top-p 0.95, top-k 20) went from 52.6 to 53.2 tok/s end to end (acceptance 20.3% to 21.5%). Each prompt ran once per mode, so that tiny gain is not an established speedup. On the earlier pre-batching rebase, server-log decode speed moved from 59.3 to 62.6 tok/s. It stays off by default because it alters sampled verification for little gain on this setup.

Enable it on the previous base with `WITH_PR423=1 setup/build_exllamav3.sh` (plus `RESET=1` when toggling an existing checkout). It has not been ported to the current base because upstream rewrote `DFlash2Model.sample_from_state` for tensor parallelism and the PR's sampled branch relied on our dropped row pruning.

## Regenerating

`setup/regen_patches.sh` generates the combined diff, per-commit files under `features/`, and mail patches from a local checkout carrying the work branch. The current files came from:

```bash
setup/regen_patches.sh --repo "$WORK" 603c31c4bc6c209b9893dbdfcbaebba8753c3807 feat/rdna4-v175-neon-turbo
setup/regen_patches.sh --features patches/features --repo "$WORK" 603c31c4bc6c209b9893dbdfcbaebba8753c3807 feat/rdna4-v175-neon-turbo
```

After porting to a newer upstream commit, regenerate the patches and update `EXLLAMAV3_COMMIT` in `setup/versions.sh`.

## Licenses

ExLlamaV3 is MIT-licensed, and these patches are distributed under the same MIT license. The optional PR #423 patch is Rafa's code from a pull request to ExLlamaV3; see the PR for its terms.
