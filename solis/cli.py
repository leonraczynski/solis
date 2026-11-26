"""Obsługa zadań, historii i harmonogramu Solis w terminalu."""

import argparse
from pathlib import Path
import signal
import sqlite3
import sys
from threading import Event
from time import time

from solis import APP_NAME, __version__
from solis.engine import preparePaths
from solis.model import INTERVALS, STATUS_LABELS, dataDirectory, formatDate, formatSize
from solis.runner import Runner, executionLock
from solis.store import Store


def createParser():
    """Definiuje wspólne argumenty i operacje dostępne z terminala."""
    parser = argparse.ArgumentParser(prog=APP_NAME.lower(), description="Przyrostowe kopie zapasowe plików i katalogów.")
    parser.add_argument("--version", action="version", version=f"{APP_NAME} {__version__}")
    parser.add_argument("--data-dir", type=Path, default=dataDirectory(), help="katalog konfiguracji i historii")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("list", help="wyświetla zadania")
    for command, description in (("add", "dodaje zadanie"), ("edit", "aktualizuje zadanie")):
        editor = commands.add_parser(command, help=description)
        if command == "edit":
            editor.add_argument("id", type=int)
        editor.add_argument("source", metavar="ŹRÓDŁO", help="plik lub katalog")
        editor.add_argument("destination", metavar="CEL")
        editor.add_argument("--name", help="nazwa zadania")
        editor.add_argument("--interval", type=int, choices=INTERVALS, default=60, help="interwał w minutach")
    for command, description in (("pause", "wstrzymuje harmonogram zadania"), ("resume", "wznawia harmonogram zadania"),
                                 ("remove", "usuwa zadanie i zachowuje pliki")):
        commands.add_parser(command, help=description).add_argument("id", type=int)
    run = commands.add_parser("run", help="wykonuje kopie i kończy pracę")
    selection = run.add_mutually_exclusive_group(required=True)
    selection.add_argument("id", type=int, nargs="?", help="identyfikator wybranego zadania")
    selection.add_argument("--all", action="store_true", help="wszystkie aktywne zadania")
    selection.add_argument("--due", action="store_true", help="aktywne zadania gotowe do uruchomienia")
    commands.add_parser("watch", help="uruchamia harmonogram na pierwszym planie")
    history = commands.add_parser("history", help="wyświetla historię wykonań")
    history.add_argument("--limit", type=int, default=20, help="liczba wpisów")
    history.add_argument("--job", type=int, help="identyfikator zadania")
    return parser


def showResult(result):
    """Wyświetla wynik oraz szczegóły błędów i pominiętych elementów."""
    counts = result.progress
    print(f"{STATUS_LABELS[result.status]} · skopiowane {counts.copied} ({formatSize(counts.bytes_copied)})"
          f" · bez zmian {counts.unchanged} · pominięte {counts.skipped} · błędy {counts.errors}", flush=True)
    if result.details:
        print(result.details, flush=True)


def showStart(job):
    """Identyfikuje zadanie w strumieniu wyjściowym harmonogramu."""
    print(f"{formatDate(time())} · #{job.id} {job.name}", flush=True)


def runJobs(store, args):
    """Wykonuje wskazane kopie, obsługując sygnały zakończenia procesu."""
    cancel = Event()

    def requestStop(_signum, _frame):
        cancel.set()

    for signum in (signal.SIGINT, signal.SIGTERM):
        signal.signal(signum, requestStop)

    with executionLock(store.directory):
        store.recoverRuns()
        runner = Runner(store, cancel)
        if args.command == "watch":
            print("Harmonogram działa. Naciśnij Ctrl+C, aby zakończyć.", flush=True)
            while not cancel.is_set():
                completed = runner.runOne(on_start=showStart)
                if completed:
                    showResult(completed[1])
                else:
                    cancel.wait(2)
            return 0

        ids = [args.id] if args.id is not None else [job.id for job in store.jobs() if not job.paused]
        exit_code = 0
        for job_id in ids:
            completed = runner.runOne(job_id, due_only=args.due, on_start=showStart)
            if completed:
                result = completed[1]
                showResult(result)
                if result.status == "failed":
                    exit_code = 1
            if cancel.is_set():
                return 130
        return exit_code


def main():
    """Obsługuje polecenie i zwraca kod przydatny w skryptach i jednostkach systemd."""
    parser = createParser()
    args = parser.parse_args(sys.argv[1:] or ["--help"])
    if args.command == "history" and args.limit < 1:
        parser.error("--limit musi być dodatni")
    try:
        store = Store(args.data_dir.resolve())
        if args.command == "list":
            for job in store.jobs():
                schedule = "Wstrzymane" if job.paused else f"Co {INTERVALS[job.interval]} min"
                print(f"#{job.id} {job.name} · {schedule} · {STATUS_LABELS.get(job.latest_status, 'Oczekuje')}")
                print(f"  {job.source} → {job.destination}")
        elif args.command in ("add", "edit"):
            source, destination = preparePaths(args.source, args.destination)
            name = (args.name or "").strip() or Path(source).name or source
            job_id = store.saveJob(name, source, destination, INTERVALS.index(args.interval), getattr(args, "id", None))
            print(f"Zapisano zadanie #{job_id}.")
        elif args.command in ("pause", "resume"):
            store.setPaused(args.id, args.command == "pause")
        elif args.command == "remove":
            store.removeJob(args.id)
        elif args.command == "history":
            for run in store.history(args.limit, args.job):
                print(f"{formatDate(run.started_at)} · #{run.job_id} {run.name}")
                showResult(run.result)
        else:
            return runJobs(store, args)
    except (OSError, ValueError, RuntimeError, sqlite3.Error) as error:
        print(f"Błąd: {error}", file=sys.stderr)
        return 1
    return 0
