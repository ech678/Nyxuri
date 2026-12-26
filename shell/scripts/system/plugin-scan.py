import hashlib
import os
import stat
import sys

MAGIC = b"@@NYXURI-SCAN@@ 1 "
PRUNE_NAMES = frozenset((b".git", b".github", b"__pycache__"))
EXCLUDE_MARKERS = (b"/__pycache__/", b"/.git/", b"/.github/")
DEFAULT_I18N_PATTERN = b"*/i18n/*.toml"
MAX_FILE_BYTES = 2097152
MAX_TOTAL_BYTES = 8388608


def hexed(data):
    if not data:
        return b"-"
    return data.hex().encode("ascii")


def read_hexed(path):
    with open(path, "rb") as handle:
        return hexed(handle.read())


def join_path(parent, name):
    if parent.endswith(b"/"):
        return parent + name
    return parent + b"/" + name


def leaf_name(path):
    index = path.rfind(b"/")
    if index < 0:
        return path
    return path[index + 1:]


def strip_suffix(text, suffix):
    if suffix and text.endswith(suffix):
        return text[:-len(suffix)]
    return text


def strip_i18n_suffix(path):
    index = path.rfind(b"/i18n/")
    if index < 0:
        return path
    return path[:index]


def strip_prefix(text, prefix):
    if text.startswith(prefix):
        return text[len(prefix):]
    return text


def path_excluded(path):
    for marker in EXCLUDE_MARKERS:
        if marker in path:
            return True
    return False


def make_i18n_matcher(pattern):
    if pattern == DEFAULT_I18N_PATTERN:
        return lambda path: b"/i18n/" in path and path.endswith(b".toml")
    import fnmatch
    return lambda path: fnmatch.fnmatchcase(path, pattern)


def entry_kind(mode):
    if stat.S_ISREG(mode):
        return b"f"
    if stat.S_ISDIR(mode):
        return b"d"
    if stat.S_ISLNK(mode):
        return b"l"
    if stat.S_ISFIFO(mode):
        return b"p"
    if stat.S_ISSOCK(mode):
        return b"s"
    if stat.S_ISBLK(mode):
        return b"b"
    if stat.S_ISCHR(mode):
        return b"c"
    return b"?"


def classify_entry(entry):
    if entry.is_symlink():
        return b"l"
    if entry.is_dir(follow_symlinks=False):
        return b"d"
    if entry.is_file(follow_symlinks=False):
        return b"f"
    return entry_kind(entry.stat(follow_symlinks=False).st_mode)


def usable_root(root):
    return bool(root) and os.path.isdir(root)


def can_scan_root(root):
    return usable_root(root) and not os.path.islink(root)


def config_dirs(root):
    if not can_scan_root(root):
        return []
    found = []
    with os.scandir(root) as iterator:
        for entry in iterator:
            if entry.name in PRUNE_NAMES:
                continue
            if entry.is_dir(follow_symlinks=False):
                found.append(join_path(root, entry.name))
    return found


def manifests_in(root):
    if not can_scan_root(root):
        return []
    found = []
    with os.scandir(root) as iterator:
        for entry in iterator:
            if not entry.is_dir(follow_symlinks=False):
                continue
            first_path = join_path(root, entry.name)
            with os.scandir(first_path) as children:
                for child in children:
                    if child.name != b"manifest.toml":
                        continue
                    if not child.is_file(follow_symlinks=False):
                        continue
                    manifest_path = join_path(first_path, child.name)
                    if not path_excluded(manifest_path):
                        found.append(manifest_path)
    found.sort()
    return found


def mtime_field(info):
    seconds, nanos = divmod(info.st_mtime_ns, 1000000000)
    return f"{seconds}.{nanos:09d}0".encode("ascii")


def manifest_stat_line(manifest):
    try:
        info = os.stat(manifest)
    except OSError:
        return b""
    seconds, _ = divmod(info.st_mtime_ns, 1000000000)
    return (
        str(info.st_size).encode("ascii")
        + b" "
        + str(seconds).encode("ascii")
        + b" "
        + manifest
        + b"\n"
    )


def sort_records(data):
    if not data:
        return b""
    records = data.split(b"\n")
    if data.endswith(b"\n"):
        records.pop()
    records.sort()
    return b"".join(record + b"\n" for record in records)


def revision_hash(directory, manifest, lines):
    raw = bytearray()
    raw += leaf_name(directory)
    raw += b"\0"
    raw += manifest_stat_line(manifest)
    for line in lines:
        raw += line
    return hashlib.sha256(sort_records(bytes(raw))).hexdigest().encode("ascii")


def walk_plugin(directory, with_revision, with_sources):
    chunks = []
    revisions = []
    sources = []

    def recurse(parent, relative_parent):
        with os.scandir(parent) as iterator:
            entries = list(iterator)
        for entry in entries:
            name = entry.name
            if name in PRUNE_NAMES:
                continue
            kind = classify_entry(entry)
            path = join_path(parent, name)
            relative = name if not relative_parent else join_path(relative_parent, name)
            chunks.append(kind + b" " + relative + b"\0")
            if kind == b"f":
                if with_revision and (
                    name.endswith(b".qml") or name.endswith(b".js") or name == b"qmldir"
                ):
                    info = entry.stat(follow_symlinks=False)
                    revisions.append(
                        relative
                        + b" "
                        + str(info.st_size).encode("ascii")
                        + b" "
                        + mtime_field(info)
                        + b"\n"
                    )
                if with_sources and (name.endswith(b".qml") or name.endswith(b".js")):
                    sources.append(path)
            elif kind == b"d":
                recurse(path, relative)

    recurse(directory, b"")
    return b"".join(chunks), revisions, sources


def i18n_files(root, matcher):
    if not can_scan_root(root):
        return []
    found = []

    def descend(parent, depth):
        with os.scandir(parent) as iterator:
            entries = list(iterator)
        for entry in entries:
            path = join_path(parent, entry.name)
            next_depth = depth + 1
            if next_depth == 3:
                if (
                    entry.is_file(follow_symlinks=False)
                    and matcher(path)
                    and not path_excluded(path)
                ):
                    found.append(path)
            elif entry.is_dir(follow_symlinks=False):
                descend(path, next_depth)

    descend(root, 0)
    found.sort()
    return found


def scan_sources(role, directory, dir_hex, paths, emit):
    total = 0
    for path in sorted(paths):
        with open(path, "rb") as handle:
            info = os.fstat(handle.fileno())
            if info.st_size > MAX_FILE_BYTES or total + info.st_size > MAX_TOTAL_BYTES:
                emit(role, b"limit", dir_hex, b"-", b"-")
                return
            data = handle.read()
        size = len(data)
        total += size
        if size > MAX_FILE_BYTES or total > MAX_TOTAL_BYTES:
            emit(role, b"limit", dir_hex, b"-", b"-")
            return
        relative = strip_prefix(path, directory + b"/")
        emit(role, b"source", dir_hex, hexed(relative), hexed(data))


def scan_config_root(root, emit):
    if not usable_root(root):
        return
    dirs = config_dirs(root)
    body = b"".join(path + b"\0" for path in dirs)
    emit(b"configroot", b"dirs", hexed(root), b"-", hexed(body))
    for manifest in manifests_in(root):
        directory = strip_suffix(manifest, b"/manifest.toml")
        emit(b"configroot", b"manifest", hexed(directory), b"-", read_hexed(manifest))


def scan_manifest_root(role, root, with_sources, pattern, emit):
    if not usable_root(root):
        return
    manifests = manifests_in(root)
    source_lists = {}
    for manifest in manifests:
        directory = strip_suffix(manifest, b"/manifest.toml")
        dir_hex = hexed(directory)
        emit(role, b"manifest", dir_hex, b"-", read_hexed(manifest))
        inventory, revisions, sources = walk_plugin(
            directory, role == b"firstparty", with_sources
        )
        emit(role, b"files", dir_hex, b"-", hexed(inventory))
        if role == b"firstparty":
            emit(
                role,
                b"revision",
                dir_hex,
                b"-",
                hexed(revision_hash(directory, manifest, revisions)),
            )
        if with_sources:
            source_lists[directory] = sources
    matcher = make_i18n_matcher(pattern)
    for path in i18n_files(root, matcher):
        directory = strip_i18n_suffix(path)
        language = strip_suffix(leaf_name(path), b".toml")
        emit(role, b"i18n", hexed(directory), hexed(language), read_hexed(path))
    if not with_sources:
        return
    for manifest in manifests:
        directory = strip_suffix(manifest, b"/manifest.toml")
        scan_sources(role, directory, hexed(directory), source_lists.get(directory, []), emit)


def argument(index):
    if len(sys.argv) > index:
        return os.fsencode(sys.argv[index])
    return b""


def main():
    config_root = argument(1)
    firstparty_root = argument(2)
    thirdparty_root = argument(3)
    pattern = argument(4) or DEFAULT_I18N_PATTERN
    stdout = sys.stdout.buffer

    def emit(role, kind, dir_hex, key_hex, body_hex):
        stdout.write(
            MAGIC + role + b" " + kind + b" " + dir_hex + b" " + key_hex + b" " + body_hex + b"\n"
        )

    scan_config_root(config_root, emit)
    scan_manifest_root(b"firstparty", firstparty_root, False, pattern, emit)
    scan_manifest_root(b"thirdparty", thirdparty_root, True, pattern, emit)
    stdout.flush()


if __name__ == "__main__":
    try:
        main()
    except OSError as error:
        sys.stderr.write("plugin-scan: " + str(error) + "\n")
        sys.exit(1)
