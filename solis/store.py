"""Konfiguracja zadań i historia Solis w SQLite."""

from contextlib import contextmanager
import json
import sqlite3
from pathlib import Path
from time import time

from solis.model import Job, Progress, Result, Run, INTERVALS, normalizeExclusions


class StoreError(ValueError):
    """Operacja na zadaniu jest niedostępna w jego bieżącym stanie."""


_JOBS = """
    SELECT b.id, b.name, b.source, b.destination, b.interval, b.locked, b.excluded_names, b.include_source_directory,
           r.status, coalesce(r.finished_at, r.started_at) AS latest_at
      FROM backups b
      LEFT JOIN runs r ON r.id = (SELECT id FROM runs WHERE job_id = b.id AND id > b.history_cutoff ORDER BY id DESC LIMIT 1)
"""


def readJob(row):
    """Odtwarza model zadania, również dla wierszy ze starszej bazy."""
    return Job(row["id"], row["name"] or Path(row["source"]).name or row["source"],
               row["source"], row["destination"], row["interval"], bool(row["locked"]),
               row["status"], row["latest_at"], tuple(json.loads(row["excluded_names"])),
               bool(row["include_source_directory"]))


class Store:
    """Przechowuje zadania oraz wyniki. Każda operacja otwiera własne połączenie."""

    def __init__(self, directory):
        self.directory = directory
        directory.mkdir(parents=True, exist_ok=True)
        self.path = directory / "solis.db"
        with self.connect(write=True) as db:
            db.execute("""
                CREATE TABLE IF NOT EXISTS backups (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, source TEXT, destination TEXT,
                    interval INTEGER, locked INTEGER, date TEXT, name TEXT, history_cutoff INTEGER NOT NULL DEFAULT 0,
                    excluded_names TEXT NOT NULL DEFAULT '[]',
                    include_source_directory INTEGER NOT NULL DEFAULT 0
                )
            """)
            columns = {row["name"] for row in db.execute("PRAGMA table_info(backups)")}
            if "name" not in columns:
                db.execute("ALTER TABLE backups ADD COLUMN name TEXT")
            if "history_cutoff" not in columns:
                db.execute("ALTER TABLE backups ADD COLUMN history_cutoff INTEGER NOT NULL DEFAULT 0")
            if "excluded_names" not in columns:
                db.execute("ALTER TABLE backups ADD COLUMN excluded_names TEXT NOT NULL DEFAULT '[]'")
            if "include_source_directory" not in columns:
                db.execute("ALTER TABLE backups ADD COLUMN include_source_directory INTEGER NOT NULL DEFAULT 0")
            db.execute("""
                CREATE TABLE IF NOT EXISTS runs (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, job_id INTEGER NOT NULL,
                    name TEXT NOT NULL, started_at REAL NOT NULL, finished_at REAL,
                    status TEXT NOT NULL, copied INTEGER NOT NULL DEFAULT 0,
                    unchanged INTEGER NOT NULL DEFAULT 0, skipped INTEGER NOT NULL DEFAULT 0,
                    errors INTEGER NOT NULL DEFAULT 0, bytes_copied INTEGER NOT NULL DEFAULT 0,
                    details TEXT NOT NULL DEFAULT ''
                )
            """)
            db.execute("CREATE INDEX IF NOT EXISTS runs_by_job ON runs (job_id, id)")
            db.execute("CREATE INDEX IF NOT EXISTS runs_by_finish ON runs (finished_at)")

    @contextmanager
    def connect(self, write=False):
        """Zamyka połączenie po użyciu. Operacje zapisu wykonuje w jednej transakcji."""
        db = sqlite3.connect(self.path, timeout=5)
        db.row_factory = sqlite3.Row
        try:
            with db:
                if write:
                    db.execute("BEGIN IMMEDIATE")
                yield db
        finally:
            db.close()

    def jobs(self):
        """Zwraca zadania z wynikiem ostatniej próby, w kolejności dodania."""
        with self.connect() as db:
            return [readJob(row) for row in db.execute(_JOBS + " ORDER BY b.id")]

    def saveJob(self, name, source, destination, interval, job_id=None, *, excluded_names=None):
        """Zapisuje zadanie i wykluczenia. None zachowuje listę istniejącego zadania."""
        if not 0 <= interval < len(INTERVALS):
            raise StoreError("Wybierz prawidłowy interwał.")
        exclusions = json.dumps(normalizeExclusions(excluded_names), ensure_ascii=False) if excluded_names is not None else None
        with self.connect(write=True) as db:
            if db.execute("""
                SELECT 1 FROM backups WHERE source = ? AND destination = ? AND id IS NOT ?
            """, (source, destination, job_id)).fetchone():
                raise StoreError("Zadanie z tym źródłem i celem już istnieje.")
            if job_id is None:
                return db.execute("""
                    INSERT INTO backups (name, source, destination, interval, locked, date, excluded_names,
                                         include_source_directory)
                    VALUES (?, ?, ?, ?, 0, datetime('now', 'localtime'), coalesce(?, '[]'), 1)
                """, (name, source, destination, interval, exclusions)).lastrowid
            current = self.requireIdle(db, job_id)
            if (current["source"], current["destination"]) != (source, destination):
                # Stara kopia pozostaje w historii. Nowa para lokalizacji ma własny termin.
                db.execute("""
                    UPDATE backups SET history_cutoff = coalesce((SELECT max(id) FROM runs WHERE job_id = ?), 0)
                    WHERE id = ?
                """, (job_id, job_id))
            db.execute("""
                UPDATE backups SET name = ?, source = ?, destination = ?, interval = ?,
                                   excluded_names = coalesce(?, excluded_names) WHERE id = ?
            """, (name, source, destination, interval, exclusions, job_id))
            return job_id

    def setPaused(self, job_id, paused):
        """Wstrzymuje lub wznawia harmonogram bez przerywania już rozpoczętej kopii."""
        with self.connect(write=True) as db:
            cursor = db.execute("UPDATE backups SET locked = ? WHERE id = ?", (paused, job_id))
            if not cursor.rowcount:
                raise StoreError(f"Brak zadania o numerze {job_id}.")

    def removeJob(self, job_id):
        """Usuwa konfigurację zadania. Wpisy historii przechowują jego nazwę i identyfikator."""
        with self.connect(write=True) as db:
            self.requireIdle(db, job_id)
            db.execute("DELETE FROM backups WHERE id = ?", (job_id,))

    def requireIdle(self, db, job_id):
        """Sprawdza istnienie i stan zadania wewnątrz transakcji zapisu."""
        row = db.execute(_JOBS + " WHERE b.id = ?", (job_id,)).fetchone()
        if row is None:
            raise StoreError(f"Brak zadania o numerze {job_id}.")
        if row["status"] == "running":
            raise StoreError("Poczekaj na zakończenie kopiowania.")
        return row

    def recoverRuns(self):
        """Oznacza przerwane uruchomienia po uzyskaniu blokady wykonawcy procesu."""
        with self.connect(write=True) as db:
            db.execute("""
                UPDATE runs SET status = 'cancelled', finished_at = started_at,
                                details = 'Poprzedni proces zakończył się w trakcie kopiowania.'
                WHERE status = 'running'
            """)

    def startRun(self, job_id=None, *, due_only=False):
        """Atomowo wybiera zadanie do uruchomienia i tworzy wpis historii.

        Bez identyfikatora wybiera najdłużej oczekujące zadanie. Wywołujący musi
        posiadać blokadę wykonawcy, a przy braku gotowego zadania otrzymuje None.
        """
        with self.connect(write=True) as db:
            now = time()
            if job_id is None:
                candidates = map(readJob, db.execute(_JOBS + " WHERE NOT b.locked ORDER BY latest_at, b.id"))
                job = next((job for job in candidates if job.nextRun is None or job.nextRun <= now), None)
            else:
                row = db.execute(_JOBS + " WHERE b.id = ?", (job_id,)).fetchone()
                if row is None:
                    raise StoreError(f"Brak zadania o numerze {job_id}.")
                job = readJob(row)
                if due_only and (job.paused or (job.nextRun is not None and job.nextRun > now)):
                    return None
            if job is None:
                return None
            run_id = db.execute("""
                INSERT INTO runs (job_id, name, started_at, status) VALUES (?, ?, ?, 'running')
            """, (job.id, job.name, now)).lastrowid
            return job, run_id

    def finishRun(self, run_id, result):
        """Zapisuje wynik, częściowe statystyki oraz czas zakończenia."""
        stats = result.progress
        with self.connect(write=True) as db:
            db.execute("""
                UPDATE runs SET finished_at = ?, status = ?, copied = ?, unchanged = ?,
                                skipped = ?, errors = ?, bytes_copied = ?, details = ? WHERE id = ?
            """, (time(), result.status, stats.copied, stats.unchanged, stats.skipped,
                  stats.errors, stats.bytes_copied, result.details, run_id))

    def history(self, limit=100, job_id=None):
        """Zwraca najnowsze wpisy historii, opcjonalnie ograniczone do jednego zadania."""
        with self.connect() as db:
            if job_id is None:
                rows = db.execute("SELECT * FROM runs ORDER BY id DESC LIMIT ?", (limit,))
            else:
                rows = db.execute("SELECT * FROM runs WHERE job_id = ? ORDER BY id DESC LIMIT ?", (job_id, limit))
            return [
                Run(row["id"], row["job_id"], row["name"], row["started_at"], row["finished_at"],
                    Result(row["status"], Progress(row["copied"], row["unchanged"], row["skipped"],
                                                   row["errors"], row["bytes_copied"]), row["details"]))
                for row in rows
            ]

    def summary(self, since):
        """Zwraca liczbę ukończonych kopii i plików w podanym przedziale czasu."""
        with self.connect() as db:
            return tuple(db.execute("""
                SELECT count(*), coalesce(sum(copied), 0), coalesce(sum(bytes_copied), 0)
                  FROM runs WHERE status IN ('success', 'warning') AND finished_at >= ?
            """, (since,)).fetchone())

    def dailyActivity(self, since):
        """Sumuje zakończone uruchomienia według lokalnego dnia i statusu.

        Agregacja odbywa się w SQLite. Widok tygodniowy i miesięczny korzysta
        z tych samych danych, niezależnie od limitu wyświetlanej historii.
        """
        with self.connect() as db:
            return db.execute("""
                SELECT date(finished_at, 'unixepoch', 'localtime') AS day,
                       status, count(*) AS runs, sum(bytes_copied) AS copied_bytes
                FROM runs WHERE finished_at >= ? GROUP BY day, status
            """, (since,)).fetchall()
