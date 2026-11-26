"""Przyrostowe kopiowanie katalogów z atomową podmianą pojedynczych plików."""

import os
from pathlib import Path
import shutil
import stat
from tempfile import NamedTemporaryFile
from time import monotonic

from solis.model import Progress, Result


class CopyCancelled(Exception):
    """Wykonawca otrzymał żądanie bezpiecznego zatrzymania."""


def checkCancelled(cancel):
    """Przerywa pracę na granicy operacji, po której można posprzątać plik tymczasowy."""
    if cancel.is_set():
        raise CopyCancelled


def isLink(info):
    """Wykrywa dowiązania symboliczne oraz punkty ponownej analizy Windows, w tym junctions."""
    return stat.S_ISLNK(info.st_mode) or bool(getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)


def resolvePaths(source, destination):
    """Sprawdza źródło i katalog docelowy. Zwraca ścieżki, metadane i nazwę źródła."""
    if not source or not destination:
        raise ValueError("Podaj ścieżkę źródłową i katalog docelowy.")
    selected = Path(os.path.abspath(source))
    source = selected.resolve(strict=True)
    destination = Path(destination).resolve(strict=True)
    source_info = source.lstat()
    if not destination.is_dir() or not (stat.S_ISDIR(source_info.st_mode) or stat.S_ISREG(source_info.st_mode)):
        raise ValueError("Wybierz istniejący plik lub katalog źródłowy i istniejący katalog docelowy.")
    # Dla głównego katalogu dysku lub udziału użyj oznaczenia dysku lub udziału.
    name = selected.name or selected.drive.rsplit(os.sep, 1)[-1].rstrip(":")
    if stat.S_ISREG(source_info.st_mode):
        existing = targetInfo(destination / name)
        if existing is not None and os.path.samestat(source_info, existing):
            raise ValueError("Plik źródłowy i docelowy wskazują ten sam plik.")
    else:
        destination_info = destination.stat()
        if (
            source.is_relative_to(destination) or destination.is_relative_to(source)
            or any(os.path.samestat(source_info, path.stat()) for path in destination.parents)
            or any(os.path.samestat(destination_info, path.stat()) for path in source.parents)
            or os.path.samestat(source_info, destination_info)
        ):
            raise ValueError("Źródło i cel muszą wskazywać dwa rozłączne drzewa katalogów.")
    return source, destination, source_info, name


def preparePaths(source, destination):
    """Sprawdza wejście przed zapisem zadania i zachowuje wskazane ścieżki."""
    resolvePaths(source, destination)
    return os.path.abspath(source), os.path.abspath(destination)


def targetInfo(path):
    """Odczytuje metadane celu bez śledzenia dowiązania. Brak pliku zwraca jako None."""
    try:
        return path.lstat()
    except FileNotFoundError:
        return None


def fileSignature(info):
    """Zwraca metadane służące do wykrycia zmian pliku w trakcie kopiowania."""
    return info.st_dev, info.st_ino, info.st_mode, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def copyContents(source, temporary, signature, cancel):
    """Kopiuje dane i obsługiwane metadane z możliwością przerwania transferu."""
    if os.name == "nt":
        from solis.windows_files import copyWindowsFile

        if not copyWindowsFile(source, temporary, cancel):
            raise CopyCancelled
        return
    with source.open("rb") as input_file, temporary.open("wb") as output_file:
        if fileSignature(os.fstat(input_file.fileno())) != signature:
            raise OSError("Plik źródłowy zmienił się przed kopiowaniem.")
        while chunk := input_file.read(1024 * 1024):
            checkCancelled(cancel)
            output_file.write(chunk)
    shutil.copystat(source, temporary, follow_symlinks=False)


def copyFile(source, destination, source_info, destination_info, cancel):
    """Kopiuje plik przez plik tymczasowy w folderze celu i atomowo go publikuje.

    Zachowuje metadane obsługiwane przez platformę. Zmiana źródła lub celu wykryta
    przed publikacją przerywa operację. Błąd lub anulowanie usuwa plik tymczasowy.
    """
    temporary = None
    try:
        checkCancelled(cancel)
        signature = fileSignature(source_info)
        if fileSignature(source.lstat()) != signature:
            raise OSError("Plik źródłowy zmienił się przed kopiowaniem.")
        with NamedTemporaryFile(dir=destination.parent, prefix=".solis-", suffix=".tmp", delete=False) as output_file:
            temporary = Path(output_file.name)
        copyContents(source, temporary, signature, cancel)
        temporary_info = temporary.lstat()
        if isLink(temporary_info) or temporary_info.st_size != source_info.st_size or fileSignature(source.lstat()) != signature:
            raise OSError("Plik źródłowy zmienił się podczas kopiowania.")
        current_target = targetInfo(destination)
        original = fileSignature(destination_info) if destination_info is not None else None
        current = fileSignature(current_target) if current_target is not None else None
        if current != original:
            raise OSError("Plik docelowy zmienił się podczas kopiowania.")
        checkCancelled(cancel)
        os.replace(temporary, destination)
        temporary = None
    finally:
        if temporary is not None:
            if os.name == "nt" and (temporary_info := targetInfo(temporary)) is not None and not isLink(temporary_info):
                temporary.chmod(stat.S_IWRITE)
            temporary.unlink(missing_ok=True)


def copyIfNewer(source, destination, source_info, cancel):
    """Zapisuje nowy lub nowszy plik i zwraca liczbę bajtów. None oznacza brak zmian."""
    existing = targetInfo(destination)
    if existing is not None:
        if isLink(existing) or not stat.S_ISREG(existing.st_mode):
            raise OSError("Plik docelowy wskazuje dowiązanie lub inny typ obiektu.")
        if source_info.st_mtime_ns <= existing.st_mtime_ns:
            return None
    if os.name == "nt":
        # DirEntry.stat w Windows nie zawsze zwraca identyfikator pliku.
        source_info = source.lstat()
    if isLink(source_info) or not stat.S_ISREG(source_info.st_mode):
        raise OSError("Źródło wskazuje dowiązanie lub inny typ obiektu.")
    copyFile(source, destination, source_info, existing, cancel)
    return source_info.st_size


def copyTree(job, cancel, on_progress=None):
    """Kopiuje pojedynczy plik lub brakujące i nowsze pliki z drzewa źródłowego.

    Pomija wykluczone nazwy, dowiązania, pliki specjalne oraz wpisy z atrybutem Hidden w Windows.
    Uwzględnia puste katalogi i pozostawia pliki występujące tylko w celu.
    Zwraca liczniki również po częściowym błędzie lub anulowaniu.
    """
    copied = unchanged = skipped = errors = bytes_copied = 0
    issues = []
    last_report = 0.0
    excluded_names = {os.path.normcase(name) for name in job.excluded_names}

    def recordIssue(path, message):
        if len(issues) < 8:
            issues.append(f"{path}: {message}")

    try:
        checkCancelled(cancel)
        source, destination, source_info, name = resolvePaths(job.source, job.destination)
        if stat.S_ISREG(source_info.st_mode):
            if os.path.normcase(name) in excluded_names:
                progress = Progress(skipped=1)
            else:
                size = copyIfNewer(source, destination / name, source_info, cancel)
                progress = Progress(unchanged=1) if size is None else Progress(copied=1, bytes_copied=size)
            if on_progress:
                on_progress(progress)
            return Result("success", progress)

        destination_name = Path(os.path.abspath(job.destination)).name
        root_target = destination
        if job.include_source_directory and os.path.normcase(destination_name) != os.path.normcase(name):
            root_target = destination / name
        pending = [(source, root_target)]
        while pending:
            checkCancelled(cancel)
            folder, target_folder = pending.pop()
            try:
                folder_info = folder.lstat()
                if isLink(folder_info) or not stat.S_ISDIR(folder_info.st_mode):
                    raise OSError("Katalog źródłowy został zastąpiony podczas kopiowania.")
                if target_folder != destination:
                    target_folder.mkdir(exist_ok=True)
                target_folder_info = target_folder.lstat()
                if isLink(target_folder_info) or not stat.S_ISDIR(target_folder_info.st_mode):
                    raise OSError("Katalog docelowy wskazuje dowiązanie lub inny typ obiektu.")
                with os.scandir(folder) as entries:
                    for entry in entries:
                        checkCancelled(cancel)
                        target = target_folder / entry.name
                        try:
                            excluded = excluded_names and os.path.normcase(entry.name) in excluded_names
                            info = None if excluded else entry.stat(follow_symlinks=False)
                            if info is None or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_HIDDEN:
                                skipped += 1
                            elif isLink(info) or not (stat.S_ISREG(info.st_mode) or stat.S_ISDIR(info.st_mode)):
                                skipped += 1
                                recordIssue(entry.path, "Pominięto dowiązanie lub plik specjalny.")
                            elif stat.S_ISDIR(info.st_mode):
                                pending.append((Path(entry.path), target))
                            else:
                                source_file = Path(entry.path)
                                size = copyIfNewer(source_file, target, info, cancel)
                                if size is None:
                                    unchanged += 1
                                else:
                                    copied += 1
                                    bytes_copied += size
                        except OSError as error:
                            errors += 1
                            recordIssue(entry.path, error)
                        if on_progress and monotonic() - last_report >= 0.25:
                            last_report = monotonic()
                            on_progress(Progress(copied, unchanged, skipped, errors, bytes_copied))
            except OSError as error:
                errors += 1
                recordIssue(folder, error)
    except CopyCancelled:
        return Result("cancelled", Progress(copied, unchanged, skipped, errors, bytes_copied), "\n".join(issues))
    except (OSError, ValueError, RuntimeError) as error:
        errors += 1
        recordIssue(job.source, error)

    if errors:
        status = "failed"
    elif issues:
        status = "warning"
    else:
        status = "success"
    return Result(status, Progress(copied, unchanged, skipped, errors, bytes_copied), "\n".join(issues))
