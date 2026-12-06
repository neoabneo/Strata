#!/bin/sh
# v3 = the packaging stages only, against the binaries already built by build-avx-cuda12-linux-v2.sh.
# Why a new round: collect_libs.py calls anything resolving under /usr/lib/x86_64-linux-gnu a distribution library,
# and on Ubuntu the CUDA runtime lives exactly there, so v2 left libcublas.so.12 and libcudart.so.12 to the OS.
# The T3610 has the driver's libcuda.so.1 only (no CUDA toolkit), and the shipped 5810 package carries
# libcublas.so.12 + libcublasLt.so.12 + libcudart.so.12, so --also must force them in under their sonames.
set -eu
repo=/home/nw/Strata-0.2.8
build=/home/nw/build-avx-cuda12-v2
stage=/home/nw/stage-avx-cuda12-v3
out=/home/nw/out-engine-avx-cuda12-v3
archs=60
mindriver=575.51
py=python3
mark() { echo "@@ $1 rc=$2"; }

cd "$repo"
cudafull=$(nvcc --version | sed -n "s/.*release \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p" | head -1)
ver=$(sed -n "s/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p" CMakeLists.txt | head -1)
echo "cudafull=$cudafull ver=$ver build=$build"
ls -l "$build/strata" "$build/libstrata_kq.so"

echo "--- stage"
rm -rf "$stage"; mkdir -p "$stage"
cp "$build/strata" "$stage/"
cp "$build/libstrata_kq.so" "$stage/"
echo "{\"version\": \"$ver\", \"source\": \"build-avx-cuda12-linux-v2.sh isa-floor=avx host=gcc-13\", \"archs\": \"$archs\", \"cuda\": \"$cudafull\", \"portable\": false}" > "$stage/BUILD.json"
cat "$stage/BUILD.json"

echo "--- collect libs"
"$py" packaging/collect_libs.py --binary "$build/strata" --search /usr/lib/x86_64-linux-gnu --out "$stage" \
  --also "libcublasLt.so*" --also "libcublas.so*" --also "libcudart.so*" > /home/nw/build-libs-v3.log 2>&1
mark collect_libs $?
tail -8 /home/nw/build-libs-v3.log
ls -l "$stage"
echo "@@ system libs listed: $(wc -l < "$stage/SYSTEM-LIBS.txt")"

echo "--- package"
mkdir -p "$out"
"$py" packaging/package_engine.py --src "$stage" --backend cuda --version "$ver" --out "$out" \
  --arch sm_$archs --arch "compute_$archs" --min-driver nvidia=$mindriver --variant cuda12 \
  --platform linux-x86_64 --build-id "avx1-isa-floor-${cudafull}" \
  --include SYSTEM-LIBS.txt --include "libstrata_kq*" --no-picture-reader > /home/nw/build-pack-v3.log 2>&1
mark package $?
tail -14 /home/nw/build-pack-v3.log
for d in "$out"/*/; do
  ls -l "$d"
  "$py" packaging/package_engine.py --verify "$d" > /home/nw/build-verify-v3.log 2>&1
  mark verify $?
  tail -4 /home/nw/build-verify-v3.log
  "$py" packaging/binary_deps.py "$d" > /home/nw/build-deps-v3.log 2>&1
  mark binary_deps $?
  tail -12 /home/nw/build-deps-v3.log
  echo "@@ runpath: $(readelf -d "$d/strata" | grep -Eo 'rpath|runpath' | head -1)"
done
echo "PACKAGE OK v3: $out"
