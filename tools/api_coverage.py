#!/usr/bin/env python3
"""Build a declaration/export/smoke-reference matrix for Nelibc APIs."""

from __future__ import annotations

import argparse
import csv
import glob
import json
import re
import shlex
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PROFILES = {
    "zig_glibc": "build/libnelibc-zig.a",
    "gcc_glibc": "build/libnelibc-gcc.a",
    "zig_musl": "build/libnelibc-zig-musl.a",
    "tcc_glibc": "build/libnelibc-tcc.a",
    "zig_standalone": "build/libnelibc-standalone-zig.a",
    "gcc_standalone": "build/libnelibc-standalone-gcc.a",
    "tcc_standalone": "build/libnelibc-standalone-tcc.a",
}
HOST_DELEGATED = {
    name: {"zig_glibc", "gcc_glibc", "zig_musl", "tcc_glibc"}
    for name in (
        "at_quick_exit", "quick_exit",
        "glob", "globfree", "ftw", "nftw",
        "warn", "warnx", "vwarn", "vwarnx", "err", "errx", "verr", "verrx",
        "catopen", "catgets", "catclose",
        "strfmon", "strfmon_l",
        "openlog", "closelog", "syslog", "vsyslog", "setlogmask",
        "__libc_current_sigrtmin", "__libc_current_sigrtmax", "bsd_signal",
        "psiginfo", "psignal", "sigqueue", "sighold", "sigignore",
        "siginterrupt", "sigpause", "sigrelse", "sigset",
        "fork", "_Fork", "pthread_atfork", "getauxval", "secure_getenv", "__errno_location",
        "getaddrinfo", "freeaddrinfo", "gai_strerror", "getnameinfo",
        "__h_errno_location", "hstrerror", "herror",
        "sethostent", "endhostent", "gethostent", "gethostbyname", "gethostbyname2",
        "gethostbyaddr", "gethostbyname_r", "gethostbyname2_r", "gethostbyaddr_r",
        "setnetent", "endnetent", "getnetent", "getnetbyname", "getnetbyaddr",
        "setprotoent", "endprotoent", "getprotoent", "getprotobyname", "getprotobynumber",
        "setservent", "endservent", "getservent", "getservbyname", "getservbyport",
        "getservbyname_r", "getservbyport_r",
        "mbrtoc16", "mbrtoc32", "c16rtomb", "c32rtomb",
        "wctrans", "wctrans_l", "towctrans", "towctrans_l",
        "_flushlbf", "__fsetlocking", "__freading", "__fwriting", "__freadable",
        "__fwritable", "__flbf", "__fbufsize", "__fpending", "__fpurge",
        "fgetc_unlocked", "fputc_unlocked", "fread_unlocked", "fwrite_unlocked",
        "fflush_unlocked", "fileno_unlocked", "feof_unlocked", "ferror_unlocked",
        "clearerr_unlocked",
        "thrd_create", "thrd_detach", "thrd_join", "thrd_current", "thrd_equal",
        "thrd_exit", "thrd_sleep", "thrd_yield", "mtx_init", "mtx_destroy",
        "mtx_lock", "mtx_trylock", "mtx_timedlock", "mtx_unlock", "cnd_init",
        "cnd_destroy", "cnd_signal", "cnd_broadcast", "cnd_wait", "cnd_timedwait",
        "call_once", "tss_create", "tss_delete", "tss_set", "tss_get",
        "pthread_attr_init", "pthread_attr_destroy",
        "pthread_attr_setdetachstate", "pthread_attr_getdetachstate",
        "pthread_attr_setscope", "pthread_attr_getscope",
        "pthread_attr_setstacksize", "pthread_attr_getstacksize",
        "pthread_attr_setstack", "pthread_attr_getstack",
        "pthread_attr_setguardsize", "pthread_attr_getguardsize",
        "pthread_attr_setinheritsched", "pthread_attr_getinheritsched",
        "pthread_attr_setschedpolicy", "pthread_attr_getschedpolicy",
        "pthread_attr_setschedparam", "pthread_attr_getschedparam",
        "pthread_create", "pthread_cancel", "pthread_sigmask", "pthread_kill", "pthread_getcpuclockid", "pthread_join", "pthread_tryjoin_np", "pthread_timedjoin_np", "pthread_getname_np", "pthread_setname_np", "pthread_getattr_np", "pthread_getattr_default_np", "pthread_setattr_default_np", "pthread_getconcurrency", "pthread_setconcurrency", "pthread_getaffinity_np", "pthread_setaffinity_np", "pthread_detach", "pthread_equal",
        "pthread_self", "pthread_exit", "pthread_testcancel",
        "wcscoll", "wcscoll_l", "wcsxfrm", "wcsxfrm_l",
        "fwide", "fgetwc", "fgetwc_unlocked", "fgetws", "fgetws_unlocked",
        "fputwc", "fputwc_unlocked", "fputws", "fputws_unlocked",
        "getwc", "getwc_unlocked", "getwchar", "getwchar_unlocked",
        "getw", "putw",
        "putwc", "putwc_unlocked", "putwchar", "putwchar_unlocked", "ungetwc",
        "swprintf", "vswprintf",
        "fwprintf", "vfwprintf", "wprintf", "vwprintf",
        "fwscanf", "vfwscanf", "wscanf", "vwscanf",
        "swscanf", "vswscanf",
        "fscanf", "vfscanf", "scanf", "vscanf", "sscanf", "vsscanf",
        "open_wmemstream",
        "pthread_setcancelstate", "pthread_setcanceltype", "pthread_mutexattr_init",
        "pthread_getschedparam", "pthread_setschedparam", "pthread_setschedprio",
        "pthread_once",
        "pthread_key_create", "pthread_key_delete", "pthread_getspecific",
        "pthread_setspecific", "wcwidth", "towlower", "towupper",
        "iswalnum", "iswalpha", "iswblank", "iswcntrl", "iswdigit",
        "iswgraph", "iswlower", "iswprint", "iswpunct", "iswspace",
        "iswupper", "iswxdigit", "wctype", "iswctype",
        "iswalnum_l", "iswalpha_l", "iswblank_l", "iswcntrl_l",
        "iswdigit_l", "iswgraph_l", "iswlower_l", "iswprint_l",
        "iswpunct_l", "iswspace_l", "iswupper_l", "iswxdigit_l",
        "wctype_l", "iswctype_l", "towlower_l", "towupper_l",
        "newlocale", "duplocale", "freelocale", "uselocale",
        "feclearexcept", "fegetenv", "fegetexceptflag", "fegetround",
        "feholdexcept", "feraiseexcept", "fesetenv", "fesetexceptflag",
        "fesetround", "fetestexcept", "feupdateenv",
        "pthread_mutexattr_destroy", "pthread_mutexattr_settype",
        "pthread_mutexattr_gettype", "pthread_mutexattr_setpshared",
        "pthread_mutexattr_getpshared", "pthread_mutexattr_setrobust",
        "pthread_mutexattr_getrobust", "pthread_mutexattr_setprotocol",
        "pthread_mutexattr_getprotocol", "pthread_mutex_init",
        "pthread_mutex_consistent", "pthread_mutex_destroy", "pthread_mutex_lock",
        "pthread_mutex_timedlock",
        "pthread_mutex_trylock", "pthread_mutex_unlock",
        "pthread_spin_init", "pthread_spin_destroy", "pthread_spin_lock",
        "pthread_spin_trylock", "pthread_spin_unlock",
        "pthread_condattr_init", "pthread_condattr_destroy",
        "pthread_condattr_setpshared", "pthread_condattr_getpshared",
        "pthread_condattr_setclock", "pthread_condattr_getclock",
        "pthread_cond_init", "pthread_cond_destroy", "pthread_cond_wait",
        "pthread_cond_timedwait", "pthread_cond_signal",
        "pthread_cond_broadcast",
        "posix_spawn", "posix_spawnp",
        "posix_spawn_file_actions_init", "posix_spawn_file_actions_destroy",
        "posix_spawn_file_actions_addclose", "posix_spawn_file_actions_adddup2",
        "posix_spawn_file_actions_addopen", "posix_spawn_file_actions_addchdir_np",
        "posix_spawn_file_actions_addfchdir_np",
        "posix_spawnattr_init", "posix_spawnattr_destroy",
        "posix_spawnattr_getflags", "posix_spawnattr_setflags",
        "posix_spawnattr_getpgroup", "posix_spawnattr_setpgroup",
        "posix_spawnattr_getsigdefault", "posix_spawnattr_setsigdefault",
        "posix_spawnattr_getsigmask", "posix_spawnattr_setsigmask",
        "posix_spawnattr_getschedpolicy", "posix_spawnattr_setschedpolicy",
        "posix_spawnattr_getschedparam", "posix_spawnattr_setschedparam",
        "pthread_barrierattr_init", "pthread_barrierattr_destroy",
        "pthread_barrierattr_setpshared", "pthread_barrierattr_getpshared",
        "pthread_barrier_init", "pthread_barrier_destroy", "pthread_barrier_wait",
        "pthread_rwlockattr_init", "pthread_rwlockattr_destroy",
        "pthread_rwlockattr_setpshared", "pthread_rwlockattr_getpshared",
        "pthread_rwlock_init", "pthread_rwlock_destroy", "pthread_rwlock_rdlock",
        "pthread_rwlock_tryrdlock", "pthread_rwlock_timedrdlock",
        "pthread_rwlock_wrlock", "pthread_rwlock_trywrlock",
        "pthread_rwlock_timedwrlock", "pthread_rwlock_unlock",
        "sem_init", "sem_destroy", "sem_wait", "sem_timedwait",
        "sem_clockwait",
        "sem_trywait", "sem_post", "sem_getvalue", "sem_open", "sem_close",
        "sem_unlink",
    )
}
for name in (
    "gethostent_r", "getnetent_r", "getnetbyname_r", "getnetbyaddr_r",
    "getprotoent_r", "getprotobyname_r", "getprotobynumber_r", "getservent_r",
    "pthread_cond_clockwait",
    "pthread_mutex_clocklock",
    "pthread_rwlock_clockrdlock", "pthread_rwlock_clockwrlock",
    "pthread_rwlockattr_setkind_np", "pthread_rwlockattr_getkind_np",
    "pthread_mutexattr_getprioceiling", "pthread_mutexattr_setprioceiling",
    "pthread_mutex_getprioceiling", "pthread_mutex_setprioceiling",
):
    HOST_DELEGATED[name] = {"zig_glibc", "gcc_glibc", "tcc_glibc"}
for name in ("issetugid", "__freadahead", "__freadptr", "__freadptrinc", "__fseterr"):
    HOST_DELEGATED[name] = {"zig_musl"}
SMOKE_GLOBS = ("tools/*_smoke.c", "tools/*_diff.c", "tools/*_smoke.nelua",
               "tools/*_probe.c", "tools/*_checks.h")

# Only the wrappers selected by MUSL_STDIO_WRAP_FLAGS are public replacements.
MUSL_WRAPPERS = frozenset("""
    fread fwrite fflush fileno feof ferror clearerr ungetc freopen fgetpos
    fsetpos fseek ftell fseeko ftello setvbuf flockfile ftrylockfile funlockfile
    fclose localeconv setlocale atexit exit free realloc
""".split())


def remove_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    return re.sub(r"//[^\n]*", " ", text)


C_ATTRIBUTE = re.compile(r"\b__attribute__\s*\(")
C_LITERAL = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')


def remove_attributes(text: str) -> str:
    """Skip balanced GNU attributes in C text stripped of comments and literals."""
    parts = []
    start = 0
    while match := C_ATTRIBUTE.search(text, start):
        # An argument can be an expression such as aligned(sizeof(size_t)).
        depth = 1
        pos = match.end()
        while depth and pos < len(text):
            if text[pos] == "(":
                depth += 1
            elif text[pos] == ")":
                depth -= 1
            pos += 1
        if depth:
            break
        parts.append(text[start:match.start()])
        start = pos
    parts.append(text[start:])
    return " ".join(parts)


def declaration_names(text: str) -> set[str]:
    """Extract external function declarators from the project's C headers.

    This intentionally handles the declaration forms used by these headers;
    it is not a general C parser. Struct bodies, directives, and function
    bodies are removed before each top-level declaration is inspected.
    """
    text = remove_comments(text)
    text = text.replace("\\\n", " ")
    # Remove the C++ linkage opener before stripping string literals; otherwise
    # its now-empty braces look like a struct body and hide every prototype.
    text = re.sub(r'\bextern\s+"C"\s*\{', " ", text)
    text = re.sub(r"^[ \t]*#.*$", " ", text, flags=re.M)
    text = C_LITERAL.sub(" ", text)

    # Neither a struct attribute nor a helper-instantiation macro is a
    # function declarator. Both may precede a real declaration in a chunk.
    text = remove_attributes(text)
    text = re.sub(r"(?m)^[ \t]*(?:__NELIBC_COMPARE|__ISREL_DEF)\([^\n]*$", "", text)

    output: list[str] = []
    depth = 0
    for char in text:
        if char == "{":
            depth += 1
            if depth == 1:
                output.append(";")
            continue
        if char == "}":
            depth = max(0, depth - 1)
            continue
        if depth == 0:
            output.append(char)

    declarations = "".join(output).split(";")
    names: set[str] = set()
    for declaration in declarations:
        declaration = declaration.strip()
        if not declaration or declaration.startswith("typedef"):
            continue
        if re.match(r"(?:static|inline)\b", declaration):
            continue
        # Parenthesized names suppress a function-like macro, for example
        # int (ns_msg_getflag)(ns_msg, int). Do not count the return type.
        match = re.match(r"^[^()]*\(\s*([A-Za-z_]\w*)\s*\)\s*\(", declaration)
        if not match:
            # A (*name)(...) variable is not a function. A function that
            # returns a pointer still has its own name followed by '('.
            match = re.search(r"\b([A-Za-z_]\w*)\s*\((?!\s*\*)", declaration)
        if match:
            names.add(match.group(1))
    return names


# Generated ABI families and weak aliases have no literal export name in
# their Nelua source. Use the actual defining member from nm rather than
# attempting to evaluate the Nelua preprocessor during a source scan.
MEMBER_SOURCES = {
    "complex-abi-": "src/complex_abi.nelua",
    "credential-adapter-": "src/credential_adapter.nelua",
    "alloc-exports-standalone-": "src/alloc/standalone_exports.nelua",
}


def nm_functions(output: str):
    """Yield direct global definitions and their optional source attribution."""
    source = None
    for line in output.splitlines():
        if line.endswith(":"):
            # GNU nm prints member.o:, llvm-nm can print archive.a(member.o):.
            member = line[:-1].rsplit("(", 1)[-1].rstrip(")")
            source = next((path for prefix, path in MEMBER_SOURCES.items()
                           if member.startswith(prefix) and member.endswith(".o")), None)
            continue
        fields = line.split()
        if len(fields) >= 3 and fields[-2] in {"T", "W"}:
            yield fields[-1], source


def archive_exports(nm: list[str], archives: list[Path], *,
                    sources: dict[str, set[str]] | None = None) -> set[str]:
    """Direct global functions. Do not silently turn __wrap_X into X."""
    exports = set()
    for path in archives:
        output = subprocess.check_output(
            [*nm, "-g", "--defined-only", str(path)], text=True, cwd=ROOT,
            stderr=subprocess.DEVNULL,
        )
        for name, source in nm_functions(output):
            exports.add(name)
            if sources is not None and source:
                sources.setdefault(name, set()).add(source)
    return exports


def wrapped_exports(profile: str, symbols: set[str]) -> set[str]:
    if profile != "zig_musl":
        return set()
    return {name for name in MUSL_WRAPPERS if "__wrap_" + name in symbols} - symbols


NELUA_EXPORT = re.compile(r"""<cexport,\s*codename\s+['"]([A-Za-z_]\w*)['"]""")
ASM_LABEL = re.compile(r"(?m)^[ \t]*([A-Za-z_]\w*):")


def source_locations(text: str, suffix: str):
    """Yield export names and 1-based lines, preserving comment line breaks."""
    if suffix == ".nelua":
        comments = r"--\[(=*)\[.*?\]\1\]|--[^\n]*"
        pattern = NELUA_EXPORT
    elif suffix == ".S":
        comments = r"/\*.*?\*/|//[^\n]*"
        pattern = ASM_LABEL
    else:
        return
    text = re.sub(comments, lambda m: " " + "\n" * m[0].count("\n"), text, flags=re.S)
    line, pos = 1, 0
    for match in pattern.finditer(text):
        line += text.count("\n", pos, match.start(1))
        pos = match.start(1)
        yield match[1].removeprefix("__wrap_"), line


def implementation_sources(names: set[str]) -> dict[str, set[str]]:
    found = {name: set() for name in names}
    for pattern in ("src/**/*.nelua", "src/**/*.S"):
        for filename in glob.glob(pattern, root_dir=ROOT, recursive=True):
            path = ROOT / filename
            for name, line in source_locations(path.read_text(errors="replace"), path.suffix):
                if name in names:
                    found[name].add(f"{filename}#L{line}")
    return found


def source_revision() -> str | None:
    """Avoid pinning uncommitted source lines or an enclosing project's HEAD."""
    if not (ROOT / ".git").exists():
        return None

    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT, text=True,
                                       stderr=subprocess.DEVNULL).strip()

    try:
        if git("status", "--porcelain", "--", "src", "include"):
            return None
        return git("rev-parse", "HEAD")
    except (OSError, subprocess.CalledProcessError):
        return None


def source_map(sources: dict[str, set[str]], exported: set[str], revision: str | None):
    """Include all variants, with a module link for names generated at build time."""
    files = {}
    for name in sorted(sources.keys() & exported):
        if not is_public_api_name(name) or not sources[name]:
            continue
        paths = sources[name]
        anchored = {path.partition("#")[0] for path in paths if "#" in path}
        files[name] = sorted(paths - anchored)
    return {"revision": revision, "files": files}


def smoke_references(names: set[str]) -> dict[str, list[str]]:
    found = {name: [] for name in names}
    files = set()
    for pattern in SMOKE_GLOBS:
        files.update(glob.glob(pattern, root_dir=ROOT))
    for filename in sorted(files):
        text = (ROOT / filename).read_text(errors="replace")
        if filename.endswith(".nelua"):
            text = re.sub(r"--\[\[.*?\]\]|--[^\n]*", " ", text, flags=re.S)
        else:
            text = remove_comments(text)
        text = re.sub(r'"(?:\\.|[^"\\])*"', '""', text)
        for name in names & set(re.findall(r"\b[A-Za-z_]\w*\b", text)):
            found[name].append(filename)
    return found


def parse_profile(value: str) -> tuple[str, Path]:
    name, separator, filename = value.partition("=")
    if not separator or not name or not filename:
        raise argparse.ArgumentTypeError("profile must be NAME=ARCHIVE")
    return name, Path(filename)


def is_public_api_name(name: str) -> bool:
    """Exclude Nelibc internals and compiler runtime helper entry points."""
    if name.startswith(("nelibc_", "__nelibc_", "__wrap_")) or name == "_start":
        return False
    return not re.match(r"__(?:fix|float|va_arg)", name)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--nm", default="nm", help="nm command (default: nm)")
    parser.add_argument(
        "--profile", action="append", type=parse_profile,
        help="archive profile in NAME=ARCHIVE form; may be repeated",
    )
    parser.add_argument("--output", default="build/api-coverage.csv")
    parser.add_argument("--source-map", help="also write a JSON index of public definitions")
    args = parser.parse_args()

    profiles = dict(args.profile or [])
    if len(profiles) != len(args.profile or []):
        parser.error("profile names must be unique")
    if not profiles:
        profiles = DEFAULT_PROFILES
    missing_archives = [path for path in profiles.values() if not (ROOT / path).is_file()]
    if missing_archives:
        parser.error("missing archive(s): " + ", ".join(map(str, missing_archives)))

    headers = sorted(glob.glob("include/**/*.h", root_dir=ROOT, recursive=True))
    declarations: dict[str, set[str]] = {}
    for header in headers:
        names = declaration_names((ROOT / header).read_text(errors="replace"))
        for name in names:
            if not is_public_api_name(name):
                continue
            declarations.setdefault(name, set()).add(header)

    nm = shlex.split(args.nm)
    exports = {}
    generated: dict[str, set[str]] = {}
    for profile, archive in profiles.items():
        direct = archive_exports(nm, [ROOT / archive], sources=generated)
        exports[profile] = direct | wrapped_exports(profile, direct)
    symbols = set(declarations)
    for exported in exports.values():
        symbols.update(name for name in exported if is_public_api_name(name))
    sources = implementation_sources(symbols)
    for name in symbols & generated.keys():
        sources[name].update(generated[name])
    smoke = smoke_references(symbols)

    profile_names = list(profiles)
    columns = [
        "api", "status", "declared_headers", "implementation_sources",
        *profile_names, "smoke_reference_files",
    ]
    output = ROOT / args.output
    output.parent.mkdir(parents=True, exist_ok=True)
    counts = {profile: 0 for profile in profile_names}
    declared_count = 0
    with output.open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=columns)
        writer.writeheader()
        for name in sorted(symbols):
            header_list = sorted(declarations.get(name, set()))
            implementations = sorted({path.partition("#")[0] for path in sources[name]})
            present = {profile: name in exports[profile] for profile in profile_names}
            declared_count += bool(header_list)
            for profile, is_exported in present.items():
                counts[profile] += is_exported
            missing = [profile for profile, is_exported in present.items() if not is_exported]
            standalone_missing = [
                profile for profile in missing if profile.endswith("_standalone")
            ]
            unclassified_missing = [
                profile for profile in missing
                if profile not in HOST_DELEGATED.get(name, set())
            ]
            if header_list and standalone_missing:
                status = "missing-standalone-export:" + ",".join(standalone_missing)
            elif header_list and unclassified_missing:
                status = "standalone-export;unexported:" + ",".join(unclassified_missing)
            elif header_list and missing:
                status = "implemented;host-delegated:" + ",".join(missing)
            elif header_list and not implementations:
                status = "exported;source-unmapped"
            elif header_list:
                status = "implemented"
            elif implementations:
                status = "implementation-only"
            else:
                status = "export-only"
            row = {
                "api": name,
                "status": status,
                "declared_headers": ";".join(header_list),
                "implementation_sources": ";".join(implementations),
                "smoke_reference_files": ";".join(smoke.get(name, [])),
            }
            row.update({profile: "yes" if value else "no" for profile, value in present.items()})
            writer.writerow(row)

    if args.source_map:
        index = source_map(sources, set().union(*exports.values()), source_revision())
        target = ROOT / args.source_map
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(index, separators=(",", ":")) + "\n")
        print(f"Mapped exports: {len(index['files'])} -> {target}")

    print(f"Declared API names: {declared_count}")
    for profile in profile_names:
        print(f"{profile} exported functions: {counts[profile]}")
    print(f"Manifest rows: {len(symbols)} -> {output}")
    print("Smoke-reference columns indicate a name occurs in a smoke, probe or differential file;")
    print("they do not prove that every path or edge case is tested.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
