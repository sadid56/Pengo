#!/usr/bin/env bash
# Runs on the native ARM64 runner after the chroot mounts have been released.
set -euo pipefail

export LC_ALL=C

root=$1
archive=$2
report=$3
audit="$(dirname "$0")/audit.py"

mkdir -p "$report" "$(dirname "$archive")"

# Measure the previous packaging policy on this same build, including the
# original file order. No second copy of the compressed image is stored.
before=$(
  tar -C "$root" \
    --exclude='./dev/*' \
    --exclude='./proc/*' \
    --exclude='./sys/*' \
    --exclude='./tmp/*' \
    -cf - . |
    gzip -6 -n |
    wc -c
)

python3 "$audit" plan "$root" "$report" | tee "$report/summary.md"

# A sorted NUL list retains directories, hard links, dotfiles and odd names.
# Never recurse into a retained parent behind the planner's back.
tar --numeric-owner --no-recursion -C "$root" -cf - --null -T "$report/keep.list" |
  pigz -n -9 -p 2 -b 1024 > "$archive"

after=$(stat -c%s "$archive")
printf '%s\n' "$before" > "$report/baseline-bytes"

awk -v b="$before" -v a="$after" 'BEGIN {
  printf "\nOriginal %.2f MiB | Packed %.2f MiB | Saved %.2f MiB (%.1f%%)\n\n",
    b / 1048576, a / 1048576, (b - a) / 1048576, 100 * (b - a) / b
}' | tee -a "$report/summary.md"

# Verify the gzip trailer and the complete extracted filesystem. Use the
# actual tarball for the subsequent desktop and package-manager checks.
mkdir "$report/roundtrip"
pigz -dc "$archive" | tar -xpf - --numeric-owner -C "$report/roundtrip"
python3 "$audit" verify "$report/roundtrip" "$report" | tee -a "$report/summary.md"
