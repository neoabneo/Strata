#!/bin/sh
# The 5810 variant of the Strata 0.1.54 CUDA-12 engine + picture reader.
#
# Why it is a different build from the 3610's (build-avx-cuda12-linux-v2.sh / -v3.sh):
#   CPU   - the 5810 has avx avx2 bmi1 bmi2 f16c fma sse4_1 sse4_2 and no AVX-512, so this variant uses the AVX2
#           release floor (STRATA_PORTABLE=ON: ggml's AVX2+FMA+F16C+BMI2 on) instead of STRATA_ISA_FLOOR=avx, which is
#           the older-CPU build the 3610 needs (Ivy Bridge: avx sse4_1 sse4_2 only, no avx2/fma).  The two exclude
#           each other in CMakeLists.txt.
#   GPU   - the 5810's engine card is a Tesla V100-PCIE-16GB (sm_70); the 3610's is a Tesla P100 (sm_60).  Kernels are
#           built for sm_60, sm_61 and sm_70 here because packaging/package_engine.py refuses a cuda12 package without
#           all three; the 3610 build carries sm_60 only.
#   reader - built in the same round for the same architectures (#3669: a reader reused from an older build died on a
#           Pascal card with "device kernel image is invalid" while the engine ran).
# Host compiler pinned to gcc-13 for the same reason as the 3610 build: CUDA 12.4's ceiling is gcc 13, and objects from
# Ubuntu 26's default gcc 15 died on an undefined `__cxa_call_terminate`.
set -eu
repo=/home/nw/Strata-0.2.8
build=/home/nw/build-5810-avx2-v1
vbuild=/home/nw/build-5810-vision-v1
stage=/home/nw/stage-5810-avx2-v1
out=/home/nw/out-engine-5810-avx2-v1
archs="60;61;70"
mindriver=575.51
jobs=10
py=python3
mark() { echo "@@ $1 rc=$2"; }
export CC=gcc-13
export CXX=g++-13
export CUDAHOSTCXX=g++-13

cd "$repo"
cudafull=$(nvcc --version | sed -n "s/.*release \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p" | head -1)
ver=$(sed -n "s/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p" CMakeLists.txt | head -1)
real=""
for a in $(echo "$archs" | tr ";," "  "); do real="$real;${a}-real"; done
real=${real#;}
echo "@@ cudafull=$cudafull ver=$ver archs=$archs | $(cmake --version | head -1) | ninja $(ninja --version)"
echo "@@ cc=$(command -v gcc-13) cxx=$(command -v g++-13)"

echo "--- configure engine"
cmake -G Ninja -S . -B "$build" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=gcc-13 -DCMAKE_CXX_COMPILER=g++-13 -DCMAKE_CUDA_HOST_COMPILER=g++-13 \
  -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_EXPERIMENTAL_SM60=ON -DSTRATA_NATIVE_EXPERTS=ON \
  -DSTRATA_PORTABLE=ON -DSTRATA_Q6K_EXPERTS=ON -DSTRATA_MMQ_KQUANTS=ON \
  "-DCMAKE_CUDA_ARCHITECTURES=${real};70-virtual" -DSTRATA_GGML_DIR="$repo/third_party/llama.cpp" > /home/nw/build-5810-cfg-v1.log 2>&1
mark configure $?
grep -m6 -E "Check for working (C|CXX|CUDA) compiler" /home/nw/build-5810-cfg-v1.log || true

echo "--- build engine"
nice -n 10 cmake --build "$build" --target strata strata_kq -j "$jobs" > /home/nw/build-5810-compile-v1.log 2>&1
mark build $?
tail -8 /home/nw/build-5810-compile-v1.log
ls -la "$build/strata" "$build/libstrata_kq.so"

echo "--- configure picture reader"
cmake -G Ninja -S tools/vision -B "$vbuild" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=gcc-13 -DCMAKE_CXX_COMPILER=g++-13 -DCMAKE_CUDA_HOST_COMPILER=g++-13 \
  -DLLAMA_DIR="$repo/third_party/llama.cpp" -DSTRATA_VISION_CUDA=ON -DSTRATA_PORTABLE=ON -DGGML_CUDA_NCCL=OFF \
  "-DCMAKE_CUDA_ARCHITECTURES=${real};70-virtual" > /home/nw/build-5810-vcfg-v1.log 2>&1
mark vision_configure $?

echo "--- build picture reader"
nice -n 10 cmake --build "$vbuild" --target strata-vision -j "$jobs" > /home/nw/build-5810-vcompile-v1.log 2>&1
mark vision_build $?
tail -6 /home/nw/build-5810-vcompile-v1.log
ls -la "$vbuild/bin/strata-vision"

echo "--- gate: AVX2-class code present, AVX-512 and AMX absent"
objdump -d "$build/strata" > /home/nw/build-5810-objdump-v1.txt 2>/dev/null || true
for m in vfmadd231 vfmadd213 vpbroadcastw vpsllvq vcvtph2ps shlx sarx bzhi; do
  echo "@@ avx2-class $m = $(grep -cE "[[:space:]]${m}[[:space:](]" /home/nw/build-5810-objdump-v1.txt || true)"
done
echo "@@ zmm (AVX-512) encodings = $(grep -cE "%zmm[0-9]+" /home/nw/build-5810-objdump-v1.txt || true)"
echo "@@ tmm (AMX) encodings = $(grep -cE "%tmm[0-9]" /home/nw/build-5810-objdump-v1.txt || true)"
echo "@@ glibcxx needed = $(objdump -T "$build/strata" | grep -oE "GLIBCXX_[0-9.]+" | sort -V | tail -1)"
objdump -d "$vbuild/bin/strata-vision" > /home/nw/build-5810-vobjdump-v1.txt 2>/dev/null || true
echo "@@ reader avx2-class (vfmadd231) = $(grep -cE "[[:space:]]vfmadd231[[:space:](]" /home/nw/build-5810-vobjdump-v1.txt || true)"
echo "@@ reader zmm encodings = $(grep -cE "%zmm[0-9]+" /home/nw/build-5810-vobjdump-v1.txt || true)"
echo "@@ cublas kernels in the engine: $(grep -cE "cublas" /home/nw/build-5810-objdump-v1.txt || true) name refs"
rm -f /home/nw/build-5810-objdump-v1.txt /home/nw/build-5810-vobjdump-v1.txt

echo "--- stage"
rm -rf "$stage"; mkdir -p "$stage"
cp "$build/strata" "$stage/"
cp "$build/libstrata_kq.so" "$stage/"
cp "$vbuild/bin/strata-vision" "$stage/"
echo "{\"version\": \"$ver\", \"source\": \"build-5810-avx2-cuda12-v1.sh portable=avx2-floor host=gcc-13\", \"archs\": \"$archs\", \"cuda\": \"$cudafull\", \"portable\": true, \"vision_archs\": \"$archs\"}" > "$stage/BUILD.json"
cat "$stage/BUILD.json"

echo "--- collect libs"
"$py" packaging/collect_libs.py --binary "$build/strata" --search /usr/lib/x86_64-linux-gnu --out "$stage" \
  --also "libcublasLt.so*" --also "libcublas.so*" --also "libcudart.so*" > /home/nw/build-5810-libs-v1.log 2>&1
mark collect_libs $?
tail -6 /home/nw/build-5810-libs-v1.log
echo "@@ system libs listed: $(wc -l < "$stage/SYSTEM-LIBS.txt")"

echo "--- package"
mkdir -p "$out"
"$py" packaging/package_engine.py --src "$stage" --backend cuda --version "$ver" --out "$out" \
  --arch sm_60 --arch sm_61 --arch sm_70 --arch compute_70 --min-driver nvidia=$mindriver --variant cuda12 \
  --platform linux-x86_64 --build-id "avx2-portable-${cudafull}" \
  --include SYSTEM-LIBS.txt --include "libstrata_kq*" > /home/nw/build-5810-pack-v1.log 2>&1
mark package $?
tail -14 /home/nw/build-5810-pack-v1.log
for d in "$out"/*/; do
  ls -l "$d"
  "$py" packaging/package_engine.py --verify "$d" > /home/nw/build-5810-verify-v1.log 2>&1
  mark verify $?
  tail -4 /home/nw/build-5810-verify-v1.log
  "$py" packaging/binary_deps.py "$d" > /home/nw/build-5810-deps-v1.log 2>&1
  mark binary_deps $?
  tail -12 /home/nw/build-5810-deps-v1.log
done
echo "BUILD OK 5810 v1: $out"
