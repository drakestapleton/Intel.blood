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

Omega writes Intel's own GPU machine code (Xe2 and Xe3) and OpenCL SPIR-V straight from Omega source. This is the early stage: the kernels are built and checked in software, and the first run on an Intel GPU is next.

<img src="media/brand/header-serve.png" alt="" width="100%">

## Build it

On Linux x86-64:

```sh
git clone https://github.com/drakestapleton/omega-mv && cd omega-mv
git checkout ded69d01   # Omega 2.1.7
{ printf 'target x86linux\nom2\n'; cat $(cat gpu/tile/compiler.units) gpu/tile/tilec.om; } \
  | seed/out/omc-x86_64 > tilec && chmod +x tilec
./tilec selftest
./tilec emit-xe --chips seed/ng/target/chips.tsv --chip intel-xe2-b60 \
  --op mxfp4_moe_gemm --out moe.bin --cert moe.cert
```

The Arc and Panther Lake launchers are built into the compiler:

```sh
seed/out/omc-x86_64 --build-app intel-xe-launch --target x86linux --out xe-launch
seed/out/omc-x86_64 --build-app intel-xe3-launch --target x86linux --out xe3-launch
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
| Xe launcher self-test and dry run | **pass** |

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
  S["Omega source"] --> O(["omc<br/>Omega compiler"])
  O --> X["Xe2 / Xe3<br/>machine code"]
  O --> V["OpenCL<br/>SPIR-V"]
  X --> G["Intel GPU"]
  V --> G
```

<img src="media/brand/header-more.png" alt="" width="100%">

## Up next

1. Run the [qualification kit](https://github.com/drakestapleton/omega-mv/tree/main/gpu/intel/hw_qual) on an Arc B580 or B60 card.
2. Switch on direct launch after that first run.
3. Update the live OpenCL runner to the 2.1.7 program layout.
4. Build the serving endpoint on top.

<img src="media/brand/header-license.png" alt="" width="100%">

## License and Attribution

MIT License. See [LICENSE](LICENSE) and [NOTICE](NOTICE). Intel, Arc and Xe are trademarks of Intel Corporation. Intel.blood is an independent project by Drake Stapleton.
