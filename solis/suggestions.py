"""Podpowiada wykluczenia na podstawie nazw katalogów źródłowych."""

from collections import deque
import os
import stat
from time import monotonic


SUGGESTED_DIRECTORY_NAMES = (
    "node_modules", "node-modules", ".pnpm-store", "bower_components",
    ".next", ".nuxt", ".parcel-cache", ".gradle", ".venv", "__pycache__",
    ".pytest_cache", ".mypy_cache", ".ruff_cache", ".ai", "ai",
)


def scanExclusionNames(source, cancel, *, entry_limit=24000):
    """Zwraca rozpoznane nazwy i flagę częściowego skanu.

    Przegląda poziomy drzewa kolejno. Pomija zawartość rozpoznanych katalogów,
    dowiązania i punkty ponownej analizy. Nie otwiera plików. Kończy po
    anulowaniu, błędach dostępu do drzewa lub przekroczeniu budżetu skanu.
    """
    if cancel.is_set() or not os.path.isdir(source):
        return [], False

    pending = deque([source])
    found = {}
    candidates = set(SUGGESTED_DIRECTORY_NAMES)
    incomplete = False
    deadline = monotonic() + 2
    while pending and len(found) < len(candidates):
        folder = pending.popleft()
        try:
            with os.scandir(folder) as entries:
                for entry in entries:
                    if cancel.is_set():
                        return [], False
                    if entry_limit <= 0 or monotonic() >= deadline:
                        return [found[name] for name in SUGGESTED_DIRECTORY_NAMES if name in found], True
                    entry_limit -= 1
                    try:
                        if not entry.is_dir(follow_symlinks=False):
                            continue
                        if os.name == "nt" and entry.stat(follow_symlinks=False).st_file_attributes & (
                            stat.FILE_ATTRIBUTE_HIDDEN | stat.FILE_ATTRIBUTE_REPARSE_POINT
                        ):
                            continue
                    except OSError:
                        incomplete = True
                        continue
                    name = os.path.normcase(entry.name)
                    if name in candidates:
                        found.setdefault(name, entry.name)
                    else:
                        pending.append(entry.path)
        except OSError:
            incomplete = True
    return [found[name] for name in SUGGESTED_DIRECTORY_NAMES if name in found], incomplete


def queueExclusionSuggestions(source, revision, cancel, results):
    """Zwraca wynik przez kolejkę, bez odwołań do zniszczonych obiektów Qt."""
    names, incomplete = [], True
    try:
        names, incomplete = scanExclusionNames(source, cancel)
    finally:
        results.put((revision, cancel, names, incomplete))
