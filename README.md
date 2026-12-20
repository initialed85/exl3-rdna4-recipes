# EXL3 on RX 9070 XT

Run **Qwen4-35B-A3B** (256k daily driver or **native 1M context**) and **Muse-Glimmer-1.5-30B** (256k at 3.0 bpw or 128k at 3.5 bpw) on a single 16 GB AMD RX 9070 XT (`gfx1201`) with DFlash2, vision, and tool calling as a local OpenAI-compatible server.

Also ships 16 GB RAM profiles for **Qwen3.8-27B** and **Inkling 2 Mini**. Built on patched [ExLlamaV3](https://github.com/turboderp-org/exllamav3) (`7c6c5b1f`, `v1.7.4` + dev) and unmodified [TabbyAPI](https://github.com/theroyallab/tabbyAPI) (`993867f`).

## Quick start

> [!NOTE]
> Linux with `amdgpu` (tested on RX 9070 XT; RX 9070 shares `gfx1201`), or [Windows 11 with WSL2](docs/wsl2.md) for Qwen3.8, Muse-Glimmer-1.5, and Inkling. **Qwen4 needs 32 GB RAM and an SSD** — on 16 GB RAM machines, pass `MODEL=glimmer`, `MODEL=qwen38`, or `MODEL=inkling`.

### Container (no host ROCm or Python needed)

Requires Docker or Podman. Downloads Qwen4 and starts TabbyAPI at `http://127.0.0.1:8096/v1` (with web chat at `/ui/`):

```bash
curl -fL https://raw.githubusercontent.com/parth-thakre/exl3-rdna4-recipes/main/install.sh | bash
```

Swap the profile by passing `| CTX=1m bash` (Qwen4 native 1M), `| MODEL=glimmer bash` (Muse-Glimmer-1.5 3.0 bpw, 256k), or `| MODEL=glimmer35 bash` (3.5 bpw, 128k).

### Host install

Install [Python 3.12 and the ROCm 7.x HIP SDK](docs/troubleshooting.md#host-packages) (~15 GB for `.venv/`), then:

```bash
git clone https://github.com/parth-thakre/exl3-rdna4-recipes && cd exl3-rdna4-recipes
setup/fetch_deps.sh && setup/make_venv.sh
setup/build_exllamav3.sh && setup/install_tabby.sh
setup/download_models.sh && serve/run_tabby_qwen4.sh
```

For Muse-Glimmer-1.5 on host: `setup/download_models.sh glimmer && serve/run_tabby_glimmer.sh` (or `glimmer35` + `QUANT=3.5`).

### Calling the API

Container installs disable auth on localhost. Host installs generate a key in `tabbyAPI/api_tokens.yml` (`-H "Authorization: Bearer $KEY"`):

```bash
curl -fsS http://127.0.0.1:8096/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"Qwen4-35B-A3B-EXL3-3.65bpw","messages":[{"role":"user","content":"What does a KV cache store?"}],"max_tokens":400}'
```

## Profiles

| Model | Context / slots | Solo code | All slots | Prefill | RAM / disk |
|:---|---:|---:|---:|---:|---:|
| [Qwen4-35B-A3B](docs/qwen4.md) | 256k / 4 | 158–180 tok/s | 226–252 tok/s | 2,632–2,808 tok/s | 32 GB / 39.6 GB |
| [Qwen4 native 1M](docs/qwen4.md#native-1m-scaling) | 1M / 1 | 98.2 tok/s | — | 1,880 tok/s | 32 GB / 39.6 GB |
| [Muse-Glimmer-1.5 (3.0 bpw)](docs/glimmer.md) | 256k / 2 | 128.2 tok/s | 207.5 tok/s | 1,223–2,133 tok/s | 16 GB / 16.3 GB |
| [Muse-Glimmer-1.5 (3.5 bpw)](docs/glimmer.md#30-vs-35-bpw) | 128k / 2 | 126.8 tok/s | 197.9 tok/s | 1,465–1,874 tok/s | 16 GB / 17.9 GB |
| [Qwen3.8-27B](docs/models.md#qwen38-27b) | 96k–128k / 3 | ~160 tok/s | ~195–200 tok/s | 1,100–1,350 tok/s | 16 GB / 14.3 GB |
| [Inkling 2 Mini](docs/models.md#inkling-2-mini) | 128k / 3 | 152.5 tok/s | 217.1 tok/s | 2,230–2,499 tok/s | 16 GB / 13.3 GB |

Sharing the GPU with a desktop? Use Qwen3.8 at 96k, [offload more Qwen4 experts to CPU](docs/qwen4.md#sharing-the-gpu), or trim [Muse-Glimmer's cache](docs/glimmer.md#sharing-the-gpu).

## Benchmarks

Direct ExLlamaV3 A/B on RX 9070 XT (ROCm 7.2, `reasoning_effort="high"`, 32k Q4 KV) comparing plain upstream `dev` (`7c6c5b1f`) against our 6-commit RDNA4 rebase (`53b2b117`):

| Model | Batch | Plain upstream | + RDNA4 WMMA | Gain |
|:---|---:|---:|---:|---:|
| Qwen4-35B-A3B (`3.65 bpw`) | `bs=1` | 107.6 tok/s | **138.9 tok/s** | **+29.1%** |
| Qwen4-35B-A3B (`3.65 bpw`) | `bs=4` | 149.8 tok/s | **174.1 tok/s** (`197.7` w/ PR #641) | **+16.2%** (`+32.0%`) |
| Muse-Glimmer-1.5 (`3.5 bpw`) | `bs=1` | 17.3 tok/s | **83.2 tok/s** | **4.82×** |
| Muse-Glimmer-1.5 (`3.5 bpw`) | `bs=2` | 27.8 tok/s | **118.8 tok/s** | **4.27×** |

Muse-Glimmer's **4.82×** jump comes from two fixes stacking together: passing raw unscaled logits to DFlash2 (`1.50×`) and enabling half-integer `3.5 bpw` in `gfx12` WMMA GEMV (`3.30×` faster verify step) — [details in docs/glimmer.md](docs/glimmer.md#why-the-rdna4-patches-give-482).

At **native 1M** (`CTX=1m`, `chunk_size: 2048`), Qwen4 holds **1,887–1,924 tok/s** prefill from 64k to 512k and **1,880 tok/s** at 1,032k (~9m 15s, **3/3 needles verbatim**, **0.96 GiB VRAM free**, 0 alloc retries). Full methodology, sampled prose rates, GPQA scores, and Radiance comparison live in [notes/measurements.md](notes/measurements.md).

## What the patches add

- **gfx12 WMMA multi-row GEMV** — verifies 2–32 draft tokens together, including sliced QKV/GDN and half-integer `1.5/2.5/3.5 bpw mul1` rates.
- **32-row graphed `GatedMLP`** — extends single-call ROCm decode graphs from 8 to 32 rows with output-dtype graph keying.
- **Split-decode attention & Q4W** — faster long-context GQA decode on 4-bit KV caches with shared-memory fallback.
- **DFlash2 `pre_scale` raw logits** — fixes acceptance (+77% relative on Muse-Glimmer) when the target `lm_head` applies `pre_scale`.
- **Now upstream in `7c6c5b1f`** — looped Inkling DFlash2 ([PR #713](https://github.com/turboderp-org/exllamav3/pull/713)) and `EXL3_DFLASH2_HOST_CB=1` (`-244 MiB` VRAM on Qwen4, `-197 MiB` on Muse-Glimmer, bit-exact on RX 9070 XT).

## Documentation

- [Qwen4 tuning, 1M scaling, quants & Radiance comparison](docs/qwen4.md)
- [Muse-Glimmer-1.5-30B: 3.0 vs 3.5 bpw, benchmarks & 4.82× breakdown](docs/glimmer.md)
- [16 GB RAM models: Qwen3.8-27B & Inkling 2 Mini](docs/models.md)
- [Troubleshooting, host ROCm packages & GPU hang triage](docs/troubleshooting.md)
- [Windows 11 with WSL2](docs/wsl2.md)
- [Container flags, storage & image builds](container/README.md) · [Open WebUI setup](serve/open-webui.md)
- [Patch breakdown (6 commits)](patches/README.md) · [Measurements](notes/measurements.md)
- [Benchmarks](bench/README.md) · [HIP kernel probes](kernels/README.md) · [Research log](notes/research-log.md) · [Reviews](notes/reviews.md)

<details><summary>Credits and licences</summary>

Independent project, not affiliated with ExLlamaV3, TabbyAPI, DFlash2, Qwen, Thinking Machines, Meta, ProCreations, RadixArk, Honkware, or aktor-lab.

- [ExLlamaV3](https://github.com/turboderp-org/exllamav3) & patches (MIT), [TabbyAPI](https://github.com/theroyallab/tabbyAPI) (AGPL-3.0), recipes ([LICENSE](LICENSE), MIT), [Qwen effort template](serve/templates/qwen4-effort-aliases.jinja) ([Apache-2.0](serve/templates/LICENSE.qwen4-apache2)).
- Weights keep their own licences (Qwen, Thinking Machines, turboderp, [ProCreations](https://huggingface.co/ProCreations/Qwen4-35B-A3B-EXL3-3.05bpw), [z-lab](https://github.com/z-lab/dflash)/[inco.ai](https://inco.ai/blog/dflash2/), [RadixArk](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2)).
- Muse-Glimmer-1.5 and its DFlash2 drafter by Meta Superintelligence Labs ([meta-models](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B), Apache-2.0); EXL3 quants by [Honkware](https://huggingface.co/Honkware/Muse-Glimmer-1.5-30B-exl3-3.0bpw) and [aktor-lab](https://huggingface.co/aktor-lab/Muse-Glimmer-1.5-30B-assistant-EXL3-4.0bpw-mixed) (Apache-2.0).
- Thanks to [Mia's AI Lab](https://github.com/MiaAI-Lab), [Rafa](https://github.com/rafatxf), [Jesse O'Brien](https://github.com/jesseobrien), TensorFold, and HermiG.

</details>
