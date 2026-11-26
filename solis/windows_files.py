"""Natywne kopiowanie danych i strumieni NTFS bez uruchamiania podprocesu."""

import ctypes
from ctypes import wintypes


PROGRESS_CONTINUE = 0
PROGRESS_STOP = 2
COPY_FILE_COPY_SYMLINK = 0x800

_progressRoutine = ctypes.WINFUNCTYPE(
    wintypes.DWORD, ctypes.c_longlong, ctypes.c_longlong, ctypes.c_longlong, ctypes.c_longlong,
    wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE, wintypes.HANDLE, wintypes.LPVOID,
)
_copyFileEx = ctypes.WinDLL("kernel32", use_last_error=True).CopyFileExW
_copyFileEx.argtypes = (wintypes.LPCWSTR, wintypes.LPCWSTR, _progressRoutine,
                        wintypes.LPVOID, ctypes.POINTER(wintypes.BOOL), wintypes.DWORD)
_copyFileEx.restype = wintypes.BOOL


def extendedPath(path):
    """Przekazuje ścieżkę bez limitu MAX_PATH do CopyFileExW, również na udziałach UNC."""
    value = str(path)
    if value.startswith("\\\\?\\"):
        return value
    if value.startswith("\\\\"):
        return "\\\\?\\UNC\\" + value[2:]
    return "\\\\?\\" + value


def copyWindowsFile(source, temporary, cancel):
    """Kopiuje plik do ścieżki tymczasowej. Zwraca False, jeśli anulowano kopiowanie."""
    @_progressRoutine
    def onCopyProgress(*_args):
        return PROGRESS_STOP if cancel.is_set() else PROGRESS_CONTINUE

    if _copyFileEx(extendedPath(source), extendedPath(temporary), onCopyProgress, None, None, COPY_FILE_COPY_SYMLINK):
        return True
    error = ctypes.get_last_error()
    if cancel.is_set():
        return False
    raise ctypes.WinError(error)
