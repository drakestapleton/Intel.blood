#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton <drake@aienos.com>
# Atlas at the direction of Drake Stapleton
# Builds the Llama runtime, the Intel tools, native Xe2 and Xe3 kernels, launchers and the live OpenCL runner into out/.
#   sh build.sh                     for this Linux machine
#   TARGET=x86linux sh build.sh     for an x86-64 PC (or a64linux for 64-bit Arm)
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd); cd "$ROOT"
OMC=$(sh get-omc.sh); T=${TARGET:-a64linux}; [ -n "${TARGET:-}" ] || [ "$(uname -m)" != x86_64 ] || T=x86linux
OUT=${OUT:-out}; mkdir -p "$OUT"; S=omega/gpu/spirv; X=omega/gpu/intel/xe
om() { # name files...
  name=$1; shift
  { printf "target %s\nom2\n" "$T"; cat "$@" | grep -vxE "om2|target [a-z0-9]+"; } | "$OMC" > "$OUT/$name.part" 2> "$OUT/err" \
    && [ -s "$OUT/$name.part" ] && [ ! -s "$OUT/err" ] || { echo "FAIL build $name: $(head -3 "$OUT/err")" >&2; exit 1; }
  chmod +x "$OUT/$name.part"; mv "$OUT/$name.part" "$OUT/$name"; echo "built $name ($(wc -c < "$OUT/$name" | tr -d " ") bytes)"
}
tile() { (cd omega && cat $(cat gpu/tile/compiler.units) gpu/tile/tilec.om) > "$OUT/tile.src"; om tilec "$OUT/tile.src"; rm "$OUT/tile.src"; }
opencl() { # the live OpenCL runner, linked to the system libOpenCL.so.1
  TT=$T; T=$HOSTT; om icd_link "$S/icd_link.om"; T=$TT
  om opencl.raw "$S/icd_slot.om" omega/seed/build/common.om "$S/opencl.om" "$S/opencl_main.om"
  "$OUT/icd_link" < "$OUT/opencl.raw" > "$OUT/opencl-run"; chmod +x "$OUT/opencl-run"; rm "$OUT/opencl.raw"; echo "linked opencl-run for $T"
}
runtime() { # the Llama runtime and its check tools, which call the system libvulkan.so.1
  OMC=$(OMC=$OMC sh get-omc-lib.sh); E=omega/om/gpu/engine
  om intel-blood src/vk.om src/kern.om $E/config.om $E/safetensors.om src/llama.om src/gen.om src/unicode.om src/tok.om src/server.om src/main.om
  om kerndump src/kern.om src/kerndump.om
}
HOSTT=a64linux; [ "$(uname -m)" != x86_64 ] || HOSTT=x86linux
Q=omega/gpu/intel/hw_qual; N=omega/gpu/tsnc
tile
om xe-launch "$X/encode.om" "$X/launch.om"
om hw-qual omega/gpu/tile/sha256_dyn.om "$N/tsnc_codec.om" "$N/tsnc_bc1.om" "$N/tsnc_mlp.om" "$Q/qual_core.om" "$Q/qual_linux.om" "$Q/qual_runner.om"
"$OMC" --build-app intel-xe3-launch --target "$T" --out "$OUT/xe3-launch"; chmod +x "$OUT/xe3-launch"; echo "built xe3-launch"
for u in llm_emit llm_conform llm_run verify; do om $u "$S/$u.om"; done
om kit omega/seed/build/common.om "$S/kit.om"
opencl; runtime
if [ "$T" = "$HOSTT" ]; then
  mkdir -p "$OUT/kernels"
  for c in intel-xe2-b60 intel-xe3-ptl; do for k in mxfp4_moe_gemm mxfp4_gemv rope_f32 sdpa_tile xmx_dpas_bf16 rmsnorm_mxfp4_moe; do
    "$OUT/tilec" emit-xe --chips omega/seed/ng/target/chips.tsv --chip $c --op $k --out "$OUT/kernels/$c.$k.bin" --cert "$OUT/kernels/$c.$k.cert" > "$OUT/err" 2>&1 || { cat "$OUT/err" >&2; exit 1; }
  done; done
  echo "wrote $(ls "$OUT"/kernels/*.bin | wc -l | tr -d ' ') native Xe kernels"
fi
rm -f "$OUT/err"
