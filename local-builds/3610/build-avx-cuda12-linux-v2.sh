#!/bin/sh
# Build the Strata 0.1.54 CUDA-12 engine for the T3610: sm_60 (Tesla P100) with STRATA_ISA_FLOOR=avx,
# because that box has AVX1 only. Built on the 5810, which already has CUDA 12.4 + cmake + ninja.
# Mirrors packaging/build_cuda_linux.sh, with PORTABLE=OFF because it and STRATA_ISA_FLOOR exclude each other.
# v2 change: docs/TROUBLESHOOTING.md ("Linux: the engine does not compile") says CUDA 12.x refuses Ubuntu
# 26.04's default gcc 15; v1 linked with gcc 15 objects and died on undefined `__cxa_call_terminate`.
# CUDA 12.4's supported host compiler ceiling is gcc 13, and g++-13 is installed here, so pin all three.
set -eu
repo=/home/nw/Strata-0.2.8
build=/home/nw/build-avx-cuda12-v2
out=/home/nw/out-engine-avx-cuda12-v2
stage=/home/nw/stage-avx-cuda12-v2
archs=60
mindriver=575.51
jobs=10
py=python3
mark() { echo "@@ $1 rc=$2"; }
export CC=gcc-13
export CXX=g++-13
export CUDAHOSTCXX=g++-13

cd "$repo"
cudafull=$(nvcc --version | sed -n "s/.*release \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p" | head -1)
echo "cudafull=$cudafull | $(cmake --version | head -1) | ninja $(ninja --version)"
echo "cc=$(command -v gcc-13) cxx=$(command -v g++-13)"
gcc-13 --version | head -1

echo "--- configure"
cmake -G Ninja -S . -B "$build" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=gcc-13 -DCMAKE_CXX_COMPILER=g++-13 -DCMAKE_CUDA_HOST_COMPILER=g++-13 \
  -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_EXPERIMENTAL_SM60=ON -DSTRATA_NATIVE_EXPERTS=ON \
  -DSTRATA_PORTABLE=OFF -DSTRATA_ISA_FLOOR=avx \
  -DSTRATA_Q6K_EXPERTS=ON -DSTRATA_MMQ_KQUANTS=ON \
  -DCMAKE_CUDA_ARCHITECTURES="${archs}-real;${archs}-virtual" \
  -DSTRATA_GGML_DIR="$repo/third_party/llama.cpp" > /home/nw/build-cfg-v2.log 2>&1
mark configure $?
grep -m6 -E "Check for working (C|CXX|CUDA) compiler" /home/nw/build-cfg-v2.log || true

echo "--- build"
nice -n 10 cmake --build "$build" --target strata strata_kq -j "$jobs" > /home/nw/build-compile-v2.log 2>&1
mark build $?
tail -12 /home/nw/build-compile-v2.log
ls -la "$build/strata" "$build/libstrata_kq.so"

echo "--- gate: no FMA / AVX2 / F16C / BMI2 encodings in the engine"
objdump -d "$build/strata" > /home/nw/build-objdump-v2.txt 2>/dev/null || true
for m in vfmadd132 vfmadd213 vfmadd231 vfmsub132 vfnmadd132 vpbroadcastb vpbroadcastw vpbroadcastd vpsllvd vpsrlvd vpsravd vpgatherdd vpmaskmovd vcvtph2ps vcvtps2ph shlx sarx shrx bzhi rorx; do
  c=$(grep -cE "[[:space:]]${m}[[:space:]]" /home/nw/build-objdump-v2.txt || true)
  echo "@@ opcode $m = $c"
done
echo "@@ glibcxx needed: $(objdump -T "$build/strata" | grep -oE 'GLIBCXX_[0-9.]+' | sort -V | tail -1)"
echo "@@ cxa_call_terminate refs: $(grep -c '__cxa_call_terminate' /home/nw/build-objdump-v2.txt || true)"
rm -f /home/nw/build-objdump-v2.txt

echo "--- stage"
rm -rf "$stage"; mkdir -p "$stage"
cp "$build/strata" "$stage/"
cp "$build/libstrata_kq.so" "$stage/"
ver=$(sed -n "s/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p" CMakeLists.txt | head -1)
echo "{\"version\": \"$ver\", \"source\": \"build-avx-cuda12-linux-v2.sh isa-floor=avx host=gcc-13\", \"archs\": \"$archs\", \"cuda\": \"$cudafull\", \"portable\": false}" > "$stage/BUILD.json"
cat "$stage/BUILD.json"

echo "--- collect libs"
"$py" packaging/collect_libs.py --binary "$build/strata" --search /usr/lib/x86_64-linux-gnu --out "$stage" --also "libcublasLt.so*" > /home/nw/build-libs-v2.log 2>&1
mark collect_libs $?
tail -8 /home/nw/build-libs-v2.log

echo "--- package"
mkdir -p "$out"
"$py" packaging/package_engine.py --src "$stage" --backend cuda --version "$ver" --out "$out" \
  --arch sm_$archs --arch "compute_$archs" --min-driver nvidia=$mindriver --variant cuda12 \
  --platform linux-x86_64 --build-id "avx1-isa-floor-${cudafull}" \
  --include SYSTEM-LIBS.txt --include "libstrata_kq*" --no-picture-reader > /home/nw/build-pack-v2.log 2>&1
mark package $?
tail -14 /home/nw/build-pack-v2.log
for d in "$out"/*/; do
  "$py" packaging/package_engine.py --verify "$d" > /home/nw/build-verify-v2.log 2>&1
  mark verify $?
  tail -4 /home/nw/build-verify-v2.log
  "$py" packaging/binary_deps.py "$d" > /home/nw/build-deps-v2.log 2>&1
  mark binary_deps $?
  tail -10 /home/nw/build-deps-v2.log
done
echo "BUILD OK v2: $out"
