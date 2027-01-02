"""FTLC compiler settings and production archive inspection.

FTLC 0.4.26 and 0.6.2 store source and definitions in the .ftlc.tu payload instead of
an ELF symbol table. Count a public name only when the same archive member
both exports it in generated C and defines it according to the compiler.
"""
import os
import re
import shlex
import subprocess


def compiler_flags(default='-O3'):
    """Match the Makefile target CPU for both the archive and its callers."""
    return shlex.split(os.environ.get('FTLCFLAGS', default))


def unit_exports(obj, *, assembly=False):
    magic = b"ftlc-unit 1\n"
    offset = obj.find(magic)
    if offset < 0:
        raise ValueError("expected an FTLC version 1 translation unit")
    pos = offset + len(magic)
    fields = {}
    while "source" not in fields:
        header_end = obj.index(b"\n", pos)
        key, length = obj[pos:header_end].decode("ascii").split()
        pos = header_end + 1
        end = pos + int(length)
        if key in fields or end < pos or obj[end:end+1] != b"\n":
            raise ValueError(f"invalid FTLC field {key}")
        fields[key] = obj[pos:end]
        pos = end + 1
    if fields.get("target") != b"x64-linux" or fields.get("lang") != b"c":
        raise ValueError("expected an x64-linux FTLC C object")
    if "defs" not in fields:
        raise ValueError("missing FTLC definition list")
    definitions = set(fields["defs"].decode().splitlines())
    exports = set()
    for line in fields["source"].decode().splitlines():
        if not line.startswith("NELUA_CEXPORT "):
            continue
        # The last parenthesized group is the function's argument list.
        proto = re.search(r"\b(\w+)\([^()]*\);$", line)
        if not proto or proto[1] not in definitions:
            raise ValueError(f"unconfirmed FTLC export: {line}")
        exports.add(proto[1])
    if assembly:
        # FTLC wraps .S in an internal translation unit. Confirm its origin
        # and definition table, but never classify vector helpers as C APIs.
        path = fields.get("file") or fields.get("path", b"")
        if (os.path.basename(path) != b"memory_x86_64.S" or exports
                or "nelibc_x86_64_sse_memcpy" not in definitions):
            raise ValueError("unexpected FTLC memory assembly unit")
    return exports


def archive_exports(archive):
    members = subprocess.check_output(["ar", "t", archive], text=True).splitlines()
    if not members or len(members) != len(set(members)):
        raise ValueError("empty FTLC archive or duplicate member")
    exports = set()
    for member in members:
        obj = subprocess.check_output(["ar", "p", archive, member])
        assembly = member == "memory_x86_64.o"
        names = unit_exports(obj, assembly=assembly)
        if not names and not assembly and member != "fallback_adapter.o":
            raise ValueError(f"no Nelua exports in {member}")
        if exports & names:
            raise ValueError(f"duplicate FTLC exports in {member}")
        exports.update(names)
    if not exports:
        raise ValueError("no Nelua exports in FTLC archive")
    return exports


if __name__ == "__main__":
    import sys

    print(f"{len(archive_exports(sys.argv[1]))} confirmed Nelua exports in the FTLC archive")
