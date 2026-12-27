"""Inspect the translation units in a production FTLC archive.

FTLC 0.4.26 stores source and definitions in the .ftlc.tu payload instead of
an ELF symbol table. Count a public name only when the same archive member
both exports it in generated C and defines it according to the compiler.
"""
import re
import subprocess


def unit_exports(obj):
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
    return exports


def archive_exports(archive):
    members = subprocess.check_output(["ar", "t", archive], text=True).splitlines()
    if not members or len(members) != len(set(members)):
        raise ValueError("empty FTLC archive or duplicate member")
    exports = set()
    for member in members:
        obj = subprocess.check_output(["ar", "p", archive, member])
        names = unit_exports(obj)
        if not names and member != "fallback_adapter.o":
            raise ValueError(f"no Nelua exports in {member}")
        if exports & names:
            raise ValueError(f"duplicate FTLC exports in {member}")
        exports.update(names)
    if not exports:
        raise ValueError("no Nelua exports in FTLC archive")
    return exports
