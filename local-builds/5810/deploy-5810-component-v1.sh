#!/bin/sh
# Install the 5810 variant package (out-engine-5810-avx2-v1) as the Terminal's engine component on the 5810,
# keeping the official component out of the way rather than deleting it.
#
# The component directory name is what the resolver looks for (version-platform-backend-variant), so replacing the
# official build means taking that name. `mv` moves 1.5 GB within one filesystem in a moment and is reversible;
# copying it would cost another 1.5 GB. Rollback: put the backup directory back under its old name and restart.
#
# Nothing here restarts the serving instance - that is a separate step so the engine log can be watched.
set -eu
out=/home/nw/out-engine-5810-avx2-v1
components=/home/nw/.local/share/strata/components/engine
name=0.1.54-linux-x86_64-cuda-cuda12
stamp=$(date +%Y%m%d-%H%M%S)
backup=/home/nw/strata-engine-backup-$stamp

leaf=$(find "$out" -mindepth 1 -maxdepth 1 -type d | head -1)
[ -n "$leaf" ] || { echo "no package directory under $out"; exit 1; }
echo "package: $leaf"
for f in strata strata-vision libstrata_kq.so engine-component.json BUILD.json; do
  [ -f "$leaf/$f" ] || { echo "package is missing $f"; exit 1; }
done
echo "== package contents"
ls -l "$leaf" | awk "NR>1 {print \$5, \$9}"
echo "== package build_id / archs"
grep -E "build_id|sm_|compute_|min_driver|nvidia" "$leaf/engine-component.json" | head -12

echo "== what is installed now"
ls -l "$components/$name" | awk "NR>1 {print \$5, \$9}"
md5sum "$components/$name/strata" "$components/$name/strata-vision" 2>/dev/null

if [ -d "$components/$name" ]; then
  mkdir -p "$backup"
  mv "$components/$name" "$backup/$name"
  echo "official component moved to $backup/$name"
fi

cp -a "$leaf" "$components/$name"
echo "== installed"
ls -l "$components/$name" | awk "NR>1 {print \$5, \$9}"
md5sum "$components/$name/strata" "$components/$name/strata-vision"
echo "rollback: mv $backup/$name $components/$name  (then restart the instance)"
