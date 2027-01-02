#!/usr/bin/env bash
# Compare two already built x86-64 trees without changing either archive.
set -euo pipefail
if (( $# < 3 )); then
    echo "usage: $0 BEFORE_DIR AFTER_DIR OUTPUT.csv [--samples N] [--cpu N]" >&2
    exit 2
fi
umask 077
before=$1
after=$2
out=$3
shift 3
tools=$(dirname "$0")
bin=$(mktemp -d)
trap 'rm -rf -- "$bin"' EXIT
zig=("${ZIG:-zig}" cc -mcpu=x86_64)
src="$bin/standalone_compare.c"
read -r -a nelua <<<"${NELUA:-nelua}"
"${nelua[@]}" -c -r --cc gcc -o "$src" "$tools/standalone_compare.nelua"
flags=(-D_GNU_SOURCE -O2 -fno-builtin -fno-sanitize=all)
static=(-DNELIBC_STANDALONE -ffreestanding -fno-stack-protector
        -nostdlib -static -no-pie -fno-pie -Wl,-e,_start)

gcc "${flags[@]}" "$src" -pthread -lresolv -o "$bin/host-gcc"
"${zig[@]}" "${flags[@]}" "$src" -pthread -lresolv -o "$bin/host-zig"
"${zig[@]}" "${flags[@]}" -target x86_64-linux-musl -static "$src" -o "$bin/host-musl"
programs=(host-gcc="$bin/host-gcc" host-zig="$bin/host-zig" host-musl="$bin/host-musl")

for profile in gcc zig tcc; do
    # Match the consumer compilers and whole-archive rules in profile-checks.mk.
    if [[ $profile == gcc ]]; then cc=(gcc); else cc=("${zig[@]}"); fi
    for rev in before after; do
        tree=${!rev}
        exe="$bin/$rev-$profile"
        "${cc[@]}" "${flags[@]}" "${static[@]}" -I"$tree/include" "$src" \
            -Wl,--whole-archive "$tree/build/libnelibc-standalone-$profile.a" \
            -Wl,--no-whole-archive -o "$exe"
        programs+=("$rev-$profile=$exe")
    done
done
python3 "$tools/profile_shootout.py" --out "$out" "$@" "${programs[@]}"
