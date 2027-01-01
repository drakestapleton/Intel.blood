<p align="center">
  <img src="media/brand/banner.webp" alt="Intel.blood: an electrified blood drop with a blue Omega core. LLM kernels for Intel GPUs, compiled by Omega." width="100%">
</p>
<p align="center">
  <img src="media/brand/badge-license.png" alt="License: MIT" height="28">
  <a href="https://github.com/drakestapleton/omega-mv"><img src="media/brand/badge-compiler.png" alt="Compiler: Omega 2.1.7" height="28"></a>
  <a href="#whats-in-it"><img src="media/brand/badge-gpu.png" alt="Intel: Xe2 and Xe3" height="28"></a>
  <img src="media/brand/badge-api.png" alt="Stage: early" height="28">
  <a href="#the-checks"><img src="media/brand/badge-coldstart.png" alt="Checks: bit exact in software" height="28"></a>
  <a href="#up-next"><img src="media/brand/badge-decode.png" alt="Next: first GPU run" height="28"></a>
</p>

# Intel.blood: LLM kernels for Intel GPUs, compiled by Omega

Omega writes Intel's own GPU machine code (Xe2 and Xe3) and SPIR-V straight from Omegese source. With it, a small Llama model answers chat requests through Vulkan, on the Intel GPU when the machine has one. This is the early stage: one request at a time, checked in software and through Intel's Vulkan compiler, with the first run on an Intel card next.

<img src="media/brand/header-serve.png" alt="" width="100%">

## Chat with a model on your Intel GPU

On Linux, x86-64 or 64-bit Arm, with Intel's Vulkan driver (Mesa):

```sh
git clone https://github.com/drakestapleton/Intel.blood && cd Intel.blood
sh build.sh                       # builds everything; fetches the Omega compiler once
MODEL=$(sh get-model.sh)          # SmolLM2-135M-Instruct, 269 MB
out/intel-blood $MODEL --chat "What is the capital of France?" --n 48
```

To serve it over HTTP on your own machine:

```sh
out/intel-blood $MODEL --serve 8080 &
curl -s localhost:8080/v1/chat/completions \
  -d '{"messages": [{"role": "user", "content": "What is the capital of France?"}], "max_tokens": 48}'
```

The program is Omega from end to end. It calls `libvulkan.so.1` itself, writes its 15 SPIR-V kernels in memory at start and picks an Intel GPU ahead of any other device (`--device N` chooses one). The same runtime matched llama.cpp word for word on six answers, on an NVIDIA GPU, in [SPIR.blood](https://github.com/drakestapleton/SPIR.blood).

- **Models:** plain Llama in safetensors files, F32, F16 or BF16.
- **Text:** the SmolLM2 tokenizer and chat format. For other Llama models, send token numbers with `--ids 1,2,3` or `"prompt": [1, 2, 3]`.
- **Server:** `/v1/chat/completions` and `/v1/completions`. Greedy answers, whole replies.

## Build the Intel kernels

On Linux, x86-64 or 64-bit Arm:

```sh
sh build.sh    # builds everything into out/
sh check.sh    # full set with spirv-val and NumPy
```

That gives you the chat runtime, 12 native GPU kernels, the Xe2 and Xe3 launchers, the hardware qualification kit and the live OpenCL runner. The first build also fetches the compiler's source with git, to make a compiler that can call `libvulkan.so.1`.

With an Intel GPU and its OpenCL driver, run the six LLM kernels on the card:

```sh
mkdir -p out/job && cp out/llm_* out/verify out/kit out/job/
cd omega && ../out/job/kit ../out/job prepare
../out/opencl-run ../out/job intel-gpu 0 0    # platform 0, device 0
```

<img src="media/brand/header-scoreboard.png" alt="" width="100%">

## The checks

Run on 2026-12-31 with Omega 2.1.7, all in software:

| Check | Result |
|---|---|
| Tile compiler self-test | **pass**, including 8 of 8 Xe machine code checks |
| Xe2 (Arc Pro B60) and Xe3 (Panther Lake) kernels | **6 of 6** built for each |
| OpenCL SPIR-V LLM kernels, official validator | **6 of 6** pass |
| The same six run in Omega's software executor | **6 of 6** bit exact to the reference |
| Xe2 and Xe3 launcher self-tests and dry run | **pass** |
| Live OpenCL runner, against a software test driver, on Arm and x86-64 | **6 of 6** bit exact |
| The runtime's 15 Vulkan kernels, official validator | **15 of 15** pass |
| The same 15 built by Intel's Vulkan driver (Mesa 25.2.8) for Arc B580, Lunar Lake and Panther Lake, with a stand-in GPU | **15 of 15** compile on each |
| Chat runtime on 5 small test models, against two references, on Mesa's CPU driver | **pass** |
| HTTP server | **24 of 24** requests answered or refused correctly |
| Planted faults: cut-off kernel, tampered result, flipped result bit | **3 of 3** caught |

The test driver ([check/test_driver.c](check/test_driver.c)) runs each kernel in software, which proves out the runner ahead of a card run. The runtime and driver rows ran on x86-64.

<img src="media/brand/header-models.png" alt="" width="100%">

## What's in it

| Kernel | What it does in a model | Native Xe | OpenCL SPIR-V |
|---|---|:---:|:---:|
| `mxfp4_moe_gemm` | mixture-of-experts matrix math, 4-bit | ✓ | |
| `mxfp4_gemv` | packed 4-bit matrix-vector | ✓ | ✓ |
| `fp8_gemv` | FP8 matrix-vector | | ✓ |
| `rope_f32` | rotary position encoding | ✓ | ✓ |
| `sdpa_tile` | attention | ✓ | ✓ |
| `xmx_dpas_bf16` | matrix multiply on Intel's XMX units | ✓ | ✓ |
| `rmsnorm_mxfp4_moe` | normalization fused with experts | ✓ | |
| `gdn_step` | gated delta recurrence | | ✓ |

<img src="media/brand/header-how.png" alt="" width="100%">

## How it works

```mermaid
flowchart LR
  S["Omegese source"] --> O(["omc<br/>Omega compiler"])
  O --> X["Xe2 / Xe3<br/>machine code"]
  O --> V["OpenCL<br/>SPIR-V"]
  X --> G["Intel GPU"]
  V --> G
```

<img src="media/brand/header-more.png" alt="" width="100%">

## Up next

1. Run the chat and the [qualification kit](omega/gpu/intel/hw_qual) on an Arc B580 or B60 card.
2. Switch on direct launch after that first run.
3. Serve the chat from the native Xe kernels.

<img src="media/brand/header-license.png" alt="" width="100%">

## License and Attribution

MIT License. See [LICENSE](LICENSE) and [NOTICE](NOTICE). Intel, Arc and Xe are trademarks of Intel Corporation. Intel.blood is an independent project by Drake Stapleton.

<p align="center"><picture><source media="(prefers-color-scheme: light)" srcset="media/hub/head-intel-light.webp"><source media="(prefers-color-scheme: dark)" srcset="media/hub/head-intel.webp"><img src="media/hub/head-intel.webp" width="100%" alt="Intel.blood: LLM kernels for Intel GPUs, compiled by Omega. Its drop hops on a chip."></picture></p>

<p align="center"><a href="https://github.com/drakestapleton/cuda.blood">CUDA</a> &nbsp;·&nbsp; <a href="https://github.com/drakestapleton/AMD.blood">AMD</a> &nbsp;·&nbsp; <b>Intel</b> &nbsp;·&nbsp; <a href="https://github.com/drakestapleton/Apple.blood">Apple</a> &nbsp;·&nbsp; <a href="https://github.com/drakestapleton/ARM.blood">ARM</a> &nbsp;·&nbsp; <a href="https://github.com/drakestapleton/x86.blood">x86</a> &nbsp;·&nbsp; <a href="https://github.com/drakestapleton/SPIR.blood">SPIR</a> &nbsp;·&nbsp; <a href="https://github.com/drakestapleton/WebGPU.blood">WebGPU</a><br><a href="https://github.com/drakestapleton">All my projects</a></p>
