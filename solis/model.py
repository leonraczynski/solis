"""Modele zadań i uruchomień współdzielone przez obydwa interfejsy."""

from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
import os

from solis import APP_NAME


# Kolejność odpowiada wartościom zapisywanym przez poprzednią wersję w SQLite.
INTERVALS = (15, 30, 60, 90, 120, 240, 480, 720, 1440, 2880)
INTERVAL_LABELS = (
    "15 minut", "30 minut", "1 godzina", "1,5 godziny", "2 godziny",
    "4 godziny", "8 godzin", "12 godzin", "24 godziny", "2 dni",
)
STATUS_LABELS = {
    "running": "W toku", "success": "Zakończona", "warning": "Z ostrzeżeniami",
    "failed": "Błąd", "cancelled": "Przerwana",
}


def normalizeExclusions(names):
    """Sprawdza pojedyncze nazwy i usuwa powtórzenia zgodnie z regułą platformy."""
    unique = {}
    for name in names:
        name = name.strip()
        if name in ("", ".", "..") or any(separator in name for separator in ("/", "\\", "\0")):
            raise ValueError("Podaj pojedynczą nazwę pliku lub katalogu, bez ścieżki.")
        unique.setdefault(os.path.normcase(name), name)
    return tuple(unique.values())


def dataDirectory():
    """Zwraca katalog danych użytkownika, uwzględniając konfigurację danej platformy."""
    if os.name == "nt":
        base = os.environ.get("APPDATA") or Path.home() / "AppData" / "Roaming"
        return Path(base) / APP_NAME
    base = Path(os.environ.get("XDG_DATA_HOME", ""))
    if not base.is_absolute():
        base = Path.home() / ".local" / "share"
    return base / APP_NAME.lower()


def formatDate(timestamp):
    """Formatuje czas zapisany w SQLite w lokalnej strefie użytkownika."""
    return datetime.fromtimestamp(timestamp).strftime("%d.%m.%Y, %H:%M") if timestamp is not None else "—"


def formatSize(size):
    """Wyświetla liczbę bajtów w jednostkach binarnych."""
    if size < 1024:
        return f"{size} B"
    value = float(size)
    for unit in ("KiB", "MiB", "GiB", "TiB", "PiB"):
        value /= 1024
        if value < 1024 or unit == "PiB":
            return f"{value:.1f} {unit}".replace(".", ",")


@dataclass(frozen=True)
class Job:
    id: int
    name: str
    source: str
    destination: str
    interval: int
    paused: bool
    latest_status: str | None = None
    latest_at: float | None = None
    excluded_names: tuple[str, ...] = ()
    include_source_directory: bool = False

    @property
    def nextRun(self):
        """Zwraca czas następnego startu, jeśli zadanie zakończyło już próbę."""
        if self.paused or self.latest_at is None or self.latest_status == "running":
            return None
        return self.latest_at + INTERVALS[self.interval] * 60


@dataclass(frozen=True)
class Progress:
    copied: int = 0
    unchanged: int = 0
    skipped: int = 0
    errors: int = 0
    bytes_copied: int = 0


@dataclass(frozen=True)
class Result:
    status: str
    progress: Progress = Progress()
    details: str = ""


@dataclass(frozen=True)
class Run:
    id: int
    job_id: int
    name: str
    started_at: float
    finished_at: float | None
    result: Result
