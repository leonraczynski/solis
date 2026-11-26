"""Koordynuje wykonanie kopii i blokuje równoległe procesy w jednym profilu."""

from contextlib import contextmanager
import errno
import os
import threading

from solis import APP_NAME
from solis.engine import copyTree
from solis.model import Progress, Result
from solis.store import StoreError


@contextmanager
def executionLock(directory):
    """Uzyskuje blokadę pliku zwalnianą przez system również przy awarii procesu."""
    with (directory / "runner.lock").open("a+b") as lock:
        try:
            if os.name == "nt":
                import msvcrt

                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl

                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as error:
            if error.errno not in (errno.EACCES, errno.EAGAIN, errno.EDEADLK):
                raise
            raise StoreError(f"W tym profilu działa już inny wykonawca kopii aplikacji {APP_NAME}.") from error
        yield


class Runner:
    """Wykonuje jedną kopię naraz. Instancja pracuje pod blokadą executionLock."""

    def __init__(self, store, cancel=None):
        self.store = store
        self.cancel = cancel if cancel is not None else threading.Event()

    def runOne(self, job_id=None, *, due_only=False, on_start=None, on_progress=None):
        """Wybiera, wykonuje i zapisuje próbę. Zwraca parę zadanie-wynik lub None."""
        if self.cancel.is_set():
            return None
        started = self.store.startRun(job_id, due_only=due_only)
        if started is None:
            return None
        job, run_id = started
        try:
            if on_start:
                on_start(job)
            result = copyTree(job, self.cancel, on_progress)
        except Exception as error:
            self.store.finishRun(run_id, Result("failed", Progress(errors=1), str(error)))
            raise
        self.store.finishRun(run_id, result)
        return job, result
