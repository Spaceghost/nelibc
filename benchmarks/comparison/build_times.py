#!/usr/bin/env python3
"""Time a fresh compile and link of the generated consumer with each prebuilt archive."""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

from ftlc import compiler_flags as ftlc_flags
from run import ROOT, generated_consumer, profiles


def recipes(args, source, dest, wraps):
    zig = [args.zig, 'cc', '-mcpu=x86_64']
    flags = ['-O2', '-fno-builtin', '-fno-stack-protector', '-fno-sanitize=all']
    obj = dest / 'consumer.o'
    for name, compiler in (
        ('gcc', ['gcc']), ('zig', zig), ('tcc', zig),
        ('zig-musl', zig + ['-target', 'x86_64-linux-musl', '-static']),
        ('cosmo', [args.cosmocc]), ('ftlc', [args.ftlc]),
    ):
        archive = args.archive_dir / f'libnelibc-{name}.a'
        commands = []
        program = dest / name
        if name == 'ftlc':
            commands.append([args.ftlc, *ftlc_flags(), source, archive, '-o', program])
        else:
            inputs = [source, archive]
            if name == 'tcc':
                commands.append([args.tcc, '-O2', '-fno-builtin', '-c', source, '-o', obj])
                inputs = [obj, archive, args.libtcc1]
            if name == 'zig-musl':
                inputs = [source, *wraps, archive]
            commands.append([*compiler, *flags, *inputs, '-lm', '-pthread', '-o', program])
        yield name, program, commands


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--cpu', type=int, default=min(os.sched_getaffinity(0)))
    p.add_argument('--rounds', type=int, default=12)
    p.add_argument('--archive-dir', type=Path, default=ROOT / 'build')
    for name in ('zig', 'tcc', 'cosmocc', 'ftlc'):
        p.add_argument('--' + name, default=os.environ.get(name.upper(), name))
    p.add_argument('--libtcc1', default=os.environ.get('TCC_LIBTCC1'))
    args = p.parse_args()
    if not args.libtcc1 or args.rounds < 1:
        p.error('supply --libtcc1 or TCC_LIBTCC1 and a positive round count')
    os.sched_setaffinity(0, {args.cpu})
    wraps = profiles(args.cosmocc, args.zig)['musl']['link']
    original = generated_consumer()
    args.out.mkdir(parents=True, exist_ok=False)
    rows = []
    commands = {}
    expected = None
    for sample in range(args.rounds + 1):
        # New paths, identical bytes. Keep the toolchain caches warm.
        dest = args.out / str(sample)
        dest.mkdir()
        source = dest / original.name
        shutil.copyfile(original, source)
        builds = list(recipes(args, source, dest, wraps))
        start = sample % len(builds)
        for order, (name, program, steps) in enumerate(builds[start:] + builds[:start], 1):
            commands.setdefault(name, [list(map(str, step)) for step in steps])
            # A subprocess timeout can make wait() poll in 50 ms steps.
            # Block on process exit inside the timed region.
            before = time.monotonic_ns()
            for step in steps:
                subprocess.run(step, check=True)
            elapsed = time.monotonic_ns() - before
            result = json.loads(subprocess.check_output([program.resolve(), '--check'], timeout=30))
            if expected is None:
                expected = result
            if result != expected or result['failures'] or result['checks'] <= 0:
                raise ValueError(f'{name} check failed in round {sample}: {result}')
            if sample:
                rows.append([name, args.cpu, sample, order, elapsed, program.stat().st_size, result['checks']])
        print('warmup' if not sample else f'round {sample}/{args.rounds}', flush=True)
    with (args.out / 'builds.csv').open('w') as stream:
        writer = csv.writer(stream, lineterminator='\n')
        writer.writerow(['profile', 'cpu', 'round', 'order', 'elapsed_ns', 'bytes', 'checks'])
        writer.writerows(rows)
    manifest = {
        'source_sha256': hashlib.sha256(original.read_bytes()).hexdigest(),
        'archive_sha256': {name: hashlib.sha256(
            (args.archive_dir / f'libnelibc-{name}.a').read_bytes()).hexdigest() for name in commands},
        'warmup_commands': commands,
    }
    (args.out / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')


if __name__ == '__main__':
    main()
