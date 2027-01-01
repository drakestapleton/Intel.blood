#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton <drake@aienos.com>
# Atlas at the direction of Drake Stapleton
# Builds everything for this machine and checks it. Ends with INTEL_BLOOD_CHECK PASS.
# The Llama runtime runs on the device it picks: an Intel GPU first, then any other Vulkan device.
# INTEL_GPU=0 skips that part, and then no GPU is opened. The trained model is checked once
# sh get-model.sh has fetched it, or from MODEL=folder.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd); cd "$ROOT"
T=$(mktemp -d); trap 'rc=$?; wait; rm -rf "$T"; exit $rc' EXIT; trap 'exit 130' INT TERM
N=0; ok() { N=$((N + 1)); echo "PASS $*"; }; no() { echo "INTEL_BLOOD_CHECK FAIL $*" >&2; exit 1; }; skip() { echo "NOT_RUN $*"; }
OMC=$(sh get-omc.sh); case "$OMC" in /*) ;; *) OMC=$ROOT/$OMC ;; esac; export OMC; B=$T/b
sha256sum --quiet -c SOURCES.sha256 || no "omega/ differs from SOURCES.sha256"
ok "source matches SOURCES.sha256, $(wc -l < SOURCES.sha256 | tr -d ' ') files"
OUT=$B sh build.sh > "$T/log" 2>&1 || no "$(tail -3 "$T/log")"
ok "everything builds: $(tail -1 "$T/log")"
in_src() { (cd omega && "$@") > "$T/o" 2>&1; }
in_src "$B/tilec" selftest && grep -q 'SELFTEST PASS' "$T/o" || no "tile compiler: $(tail -1 "$T/o")"
ok "tile compiler self-test, $(grep -o 'controls=[0-9/]*' "$T/o")"
n=0; for c in intel-xe2-b60 intel-xe3-ptl; do for f in "$B"/kernels/$c.*.bin; do
  in_src "$B/tilec" verify-xe --chips seed/ng/target/chips.tsv --chip $c --file "$f" || no "$(basename "$f"): $(tail -1 "$T/o")"; n=$((n + 1)); done; done
ok "$n native Xe2 and Xe3 kernels pass the machine code verifier"
f=$B/kernels/intel-xe2-b60.xmx_dpas_bf16.bin; head -c 1000 "$f" > "$T/cut.bin"
if in_src "$B/tilec" verify-xe --chips seed/ng/target/chips.tsv --chip intel-xe2-b60 --file "$T/cut.bin"; then no "a cut-off kernel was accepted"; fi
ok "control: a cut-off kernel is refused"
in_src "$B/xe-launch" selftest || no "Xe2 launcher: $(tail -1 "$T/o")"
in_src "$B/xe-launch" dry-run && grep -q 'DRY_RUN PASS' "$T/o" || no "Xe2 dry run: $(tail -1 "$T/o")"
in_src "$B/xe3-launch" selftest && grep -q 'SELFTEST PASS' "$T/o" || no "Xe3 launcher: $(tail -1 "$T/o")"
ok "Xe2 and Xe3 launchers, self-tests and dry run"
in_src "$B/hw-qual" --dry-run && grep -q 'DRY_RUN PASS' "$T/o" || no "qualification kit: $(tail -1 "$T/o")"
in_src "$B/hw-qual" --verify-tamper || :; grep -q 'CONTROL KILLED' "$T/o" || no "the qualification kit accepted a tampered result"
ok "hardware qualification kit, dry run, tampered result refused"
# The live OpenCL runner, against check/test_driver.c: a stand-in driver that runs each kernel in software.
if command -v "${CC:-cc}" >/dev/null 2>&1; then
  mkdir -p "$T/drv" "$T/kit"; "${CC:-cc}" -D_GNU_SOURCE -O2 -shared -fPIC -Wl,-soname,libOpenCL.so.1 -o "$T/drv/libOpenCL.so.1" check/test_driver.c
  cp "$B"/llm_* "$B/verify" "$B/kit" "$T/kit/"; (cd omega && "$T/kit/kit" "$T/kit" prepare) > "$T/o" 2>&1 || no "prepare: $(tail -1 "$T/o")"
  run() { (cd omega && SPIR_EXECUTOR=$B/llm_run SPIR_WORK=$T LD_LIBRARY_PATH=$T/drv "$B/opencl-run" "$T/kit" intel-xmx 0 0) > "$T/o" 2>&1; }
  run && grep -q '^OPENCL PASS' "$T/o" || no "live runner: $(tail -2 "$T/o")"
  ok "live OpenCL runner, $(grep -c '^kernel=' "$T/o") kernels through a software test driver (not a GPU)"
  if SPIR_FAULT=1 run; then no "the live runner accepted a wrong result"; fi
  grep -q 'FAIL result comparison' "$T/o" || no "unexpected failure: $(tail -1 "$T/o")"
  ok "control: one flipped result bit makes the live runner fail"
else skip "live runner check, no C compiler for the test driver"; fi
# The Llama runtime, on the Vulkan device it picks itself. Needs NumPy and spirv-val.
VK=NOT_RUN
if [ "${INTEL_GPU:-1}" = 1 ] && command -v python3 >/dev/null 2>&1 && python3 -I check/vulkan_run.py --list > "$T/devs" 2>/dev/null && [ -s "$T/devs" ] \
  && command -v spirv-val >/dev/null 2>&1 && python3 -I -c 'import numpy' 2>/dev/null; then
  R="$B/intel-blood"; M=${MODEL:-models/SmolLM2-135M-Instruct}; W="the GPU driver would not open the device, it may be full or busy"
  # part NAME FILE command...: 0 passed, 1 the device would not open. Anything else stops the check.
  part() { w=$1; f=$2; shift 2; rc=0; python3 "$@" > "$f" 2>&1 || rc=$?; [ $rc -ne 75 ] || { skip "$w, $W"; return 1; }; [ $rc -eq 0 ] || no "$w: $(grep -v '^PASS' "$f" | tail -3)"; }
  i=0; while [ $i -lt 15 ]; do "$B/kerndump" $i > "$T/k.spv" && spirv-val --target-env vulkan1.1 "$T/k.spv" || no "runtime kernel $i"; i=$((i + 1)); done
  ok "the official validator accepts the runtime's 15 kernels"
  mkdir "$T/rl" "$T/rm"
  part "Llama runtime" "$T/r3" check/llama.py "$R" "$T/rl" --tolerant && { VK=$(sed -n 's/^device: //p' "$T/r3"); ok "Llama runtime, $VK: $(grep -c textbook "$T/r3") small models agree with two references"; }
  if [ -f "$T/rl/m3/config.json" ]; then part "server" "$T/r4" check/server.py "$R" "$T/rl/m3" && ok "server, $(grep -c '^PASS' "$T/r4") requests answered or refused correctly"; fi
  if [ -f "$M/model.safetensors" ]; then part "trained model" "$T/r5" check/model.py "$R" "$M" "$T/rm" && { sed 's/^PASS /  /' "$T/r5"; ok "trained model"; }
  else skip "trained model, run sh get-model.sh first"; fi
else skip "Llama runtime, needs a Vulkan driver, spirv-val and NumPy"; fi
echo "INTEL_BLOOD_CHECK PASS checks=$N vulkan_device=\"$VK\" opencl_gpu=NOT_RUN"
