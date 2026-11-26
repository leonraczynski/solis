"""Okno Qt Quick, zasobnik Windows i połączenie interfejsu z silnikiem kopii."""

import ctypes
from datetime import date, datetime, time as dayTime, timedelta
from hashlib import sha256
import os
from pathlib import Path
from queue import Empty, SimpleQueue
import re
import sqlite3
import sys
from threading import Event, Thread
from time import time

import PySide6
from PySide6.QtCore import (
    QCoreApplication, QEvent, QIODevice, QLocale, QObject, Property, QSaveFile, QSettings,
    Qt, QThread, QTimer, QTranslator, QUrl, Signal, Slot,
)
from PySide6.QtGui import QDesktopServices, QFontDatabase, QIcon
from PySide6.QtNetwork import QLocalServer, QLocalSocket
from PySide6.QtWidgets import QApplication, QFileDialog, QMenu, QMessageBox, QSystemTrayIcon

from solis import APP_NAME, __version__
from solis.engine import preparePaths
from solis.model import INTERVAL_LABELS, STATUS_LABELS, dataDirectory, formatSize, normalizeExclusions
from solis.runner import Runner, executionLock
from solis.store import Store, StoreError
from solis.suggestions import queueExclusionSuggestions


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
ICON = ASSETS / "icons" / "solis.ico"
DATA_ERRORS = (OSError, ValueError, RuntimeError, sqlite3.Error)


def guiText(source, *values):
    """Tłumaczy tekst aplikacji i podstawia argumenty Qt bez zmiany danych użytkownika."""
    translated = QCoreApplication.translate("Solis", source)
    if not values:
        return translated
    return re.sub(r"%([12])", lambda match: str(values[int(match[1]) - 1]), translated)


def guiDetails(details):
    """Tłumaczy komunikaty Solis zapisane w historii, zachowując ścieżki i błędy systemowe."""
    lines = []
    for line in details.split("\n"):
        path, separator, message = line.rpartition(": ")
        missing_job = re.fullmatch(r"Brak zadania o numerze (\d+)\.", message)
        translated = guiText("Brak zadania o numerze %1.", missing_job[1]) if missing_job else guiText(message)
        lines.append(path + separator + translated)
    return "\n".join(lines)


def guiDate(timestamp):
    """Formatuje lokalny czas za pomocą formatu wybranego języka interfejsu."""
    pattern = "%d.%m.%Y, %H:%M" if QLocale().language() == QLocale.Language.Polish else "%d/%m/%Y, %H:%M"
    return datetime.fromtimestamp(timestamp).strftime(pattern) if timestamp is not None else "—"


def guiSize(size):
    """Zachowuje jednostki silnika i dostosowuje separator dziesiętny do interfejsu."""
    return formatSize(size).replace(",", QLocale().decimalPoint())


class DesktopLanguage:
    """Przechowuje preferencję profilu i przełącza katalog Qt dla okna oraz zasobnika."""

    def __init__(self, directory):
        self.settings = QSettings(str(directory / "settings.ini"), QSettings.Format.IniFormat)
        self.translator = QTranslator()
        catalogue = Path(__file__).with_name("i18n") / "solis_en.qm"
        if not self.translator.load(str(catalogue)):
            raise RuntimeError("Could not load the Solis translation catalogue.")
        self.code = None
        code = self.settings.value("interface/language", "en", type=str)
        self.apply(code if code in ("pl", "en") else "en")

    def apply(self, code):
        """Stosuje język interfejsu i odpowiadające mu formaty Qt."""
        if self.code == code:
            return
        self.code = code
        QLocale.setDefault(QLocale("en_GB" if code == "en" else "pl_PL"))
        if code == "en":
            QCoreApplication.installTranslator(self.translator)
        else:
            QCoreApplication.removeTranslator(self.translator)

    def save(self, code):
        """Zapisuje wybór w profilu użytkownika i zwraca stan operacji zapisu."""
        self.settings.setValue("interface/language", code)
        self.settings.sync()
        if self.settings.status() != QSettings.Status.NoError:
            return False
        self.apply(code)
        return True

    def close(self):
        QCoreApplication.removeTranslator(self.translator)


class BackupThread(QThread):
    """Szereguje ręczne żądania i sprawdza harmonogram poza wątkiem interfejsu."""

    started_job = Signal(object)
    progress = Signal(object)
    completed = Signal(object, object)
    failed = Signal(str)

    def __init__(self, store, parent):
        super().__init__(parent)
        self.store = store
        self.requests = SimpleQueue()
        self.cancel = Event()
        self.wakeup = Event()

    def enqueue(self, job_id):
        self.requests.put(job_id)
        self.wakeup.set()

    def stop(self):
        """Budzi wykonawcę i przerywa kopię na najbliższej bezpiecznej granicy."""
        self.cancel.set()
        self.wakeup.set()

    def run(self):
        runner = Runner(self.store, self.cancel)
        try:
            while not self.cancel.is_set():
                self.wakeup.clear()
                try:
                    job_id = self.requests.get_nowait()
                except Empty:
                    job_id = None
                try:
                    finished = runner.runOne(job_id, on_start=self.started_job.emit, on_progress=self.progress.emit)
                except StoreError as error:
                    self.completed.emit(job_id, None)
                    self.failed.emit(str(error))
                    continue
                if finished:
                    self.completed.emit(finished[0].id, finished[1])
                elif job_id is None:
                    self.wakeup.wait(2)
        except (OSError, RuntimeError, sqlite3.Error) as error:
            self.failed.emit(str(error))


def jobData(job, queued, now):
    """Formatuje zadanie dla widoku, łącznie z ręcznym żądaniem oczekującym na wykonawcę."""
    pending = job.id in queued and job.latest_status != "running"
    status = "queued" if pending else job.latest_status or "idle"
    due = job.nextRun
    if job.paused or status == "running":
        next_run = "—"
    else:
        next_run = guiText("Oczekuje") if due is None or due <= now else guiDate(due)
    return {
        "id": str(job.id), "name": job.name, "source": job.source, "destination": job.destination,
        "interval": job.interval, "intervalLabel": guiText(INTERVAL_LABELS[job.interval]), "paused": job.paused,
        "excludedNames": list(job.excluded_names),
        "status": status, "statusLabel": guiText(STATUS_LABELS.get(status, "W kolejce" if pending else "Oczekuje")),
        "nextRun": next_run, "busy": status in ("running", "queued"),
    }


def runData(run):
    """Udostępnia zapisany wynik i szczegóły diagnostyczne bez modyfikowania historii."""
    progress = run.result.progress
    return {
        "id": str(run.id), "jobId": str(run.job_id), "name": run.name,
        "started": guiDate(run.started_at), "finished": guiDate(run.finished_at),
        "status": run.result.status, "statusLabel": guiText(STATUS_LABELS[run.result.status]),
        "copied": progress.copied, "unchanged": progress.unchanged, "skipped": progress.skipped,
        "errors": progress.errors, "bytesLabel": guiSize(progress.bytes_copied), "details": guiDetails(run.result.details),
    }


def startupShortcut():
    """Zwraca ścieżkę skrótu Solis w folderze Autostart bieżącego użytkownika.

    Powłoka Windows uwzględnia przekierowanie profilu. Nieudany odczyt
    położenia folderu zgłasza OSError.
    """
    csidl_startup = 0x0007
    location = ctypes.create_unicode_buffer(260)
    if ctypes.windll.shell32.SHGetFolderPathW(None, csidl_startup, None, 0, location) != 0:
        raise OSError("Nie można odnaleźć folderu Autostart systemu Windows.")
    return Path(location.value) / f"{APP_NAME}.lnk"


class Desktop(QObject):
    """Udostępnia dane i operacje QML oraz zarządza cyklem życia okna i zasobnika."""

    jobsChanged = Signal()
    historyChanged = Signal()
    activityChanged = Signal()
    summaryChanged = Signal()
    stateChanged = Signal()
    autostartChanged = Signal()
    languageChanged = Signal()
    messageChanged = Signal()
    exclusionSuggestionsReady = Signal(int, "QStringList", bool, arguments=["revision", "names", "incomplete"])

    def __init__(self, store, icon, parent=None, *, language=None):
        super().__init__(parent)
        self.store = store
        self._language = language or DesktopLanguage(store.directory)
        self._owns_language = language is None
        self._jobs = []
        self._history = []
        self._activity = []
        self._summary = {}
        self._message = ""
        self._autostart_template = Path(QCoreApplication.applicationDirPath()) / "Autostart" / f"{APP_NAME}.lnk"
        self._autostart_available = False
        self._autostart_enabled = False
        self._queued = set()
        self._job_name = ""
        self._progress = None
        self._ready = False
        self.quitting = False
        self.engine = None
        self.window = None

        self.tray = None
        if QSystemTrayIcon.isSystemTrayAvailable():
            self.tray = QSystemTrayIcon(icon, self)
            self.tray.setToolTip(APP_NAME)
            self.menu = QMenu()
            self._show_action = self.menu.addAction(guiText("Pokaż %1", APP_NAME), self.reveal)
            self.menu.addSeparator()
            self._quit_action = self.menu.addAction(guiText("Zakończ %1", APP_NAME), self.shutdown)
            self.tray.setContextMenu(self.menu)
            self.tray.activated.connect(self.onTray)
            self.tray.show()

        self.worker = BackupThread(store, self)
        self.worker.started.connect(self.onWorkerReady)
        self.worker.started_job.connect(self.onStarted)
        self.worker.progress.connect(self.onProgress)
        self.worker.completed.connect(self.onCompleted)
        self.worker.failed.connect(self.onWorkerError)
        self.worker.finished.connect(self.onWorkerFinished)
        self.timer = QTimer(self, interval=3000)
        self.timer.timeout.connect(self.refreshVisible)
        self._suggestion_worker = None
        self._suggestion_cancel = None
        self._suggestion_request = None
        self._suggestion_results = SimpleQueue()
        self._suggestion_timer = QTimer(self, interval=90)
        self._suggestion_timer.timeout.connect(self.pollExclusionSuggestions)

    @Property("QVariantList", notify=jobsChanged)
    def jobs(self):
        return self._jobs

    @Property("QVariantList", notify=historyChanged)
    def history(self):
        return self._history

    @Property("QVariantList", notify=activityChanged)
    def activity(self):
        return self._activity

    @Property("QVariantMap", notify=summaryChanged)
    def summary(self):
        return self._summary

    @Property("QStringList", notify=languageChanged)
    def intervalLabels(self):
        return [guiText(label) for label in INTERVAL_LABELS]

    @Property(str, notify=languageChanged)
    def language(self):
        return self._language.code

    @Slot(str)
    def setLanguage(self, code):
        """Zapisuje język i aktualizuje istniejące widoki bez ponownego otwierania aplikacji."""
        if code not in ("pl", "en") or code == self.language:
            return
        if not self._language.save(code):
            self.languageChanged.emit()
            self.notify(guiText("Nie można zapisać ustawienia języka."))
            return
        self.languageChanged.emit()
        if self.tray:
            self._show_action.setText(guiText("Pokaż %1", APP_NAME))
            self._quit_action.setText(guiText("Zakończ %1", APP_NAME))
        if self.engine:
            self.engine.retranslate()
        self.clearMessage()
        self.stateChanged.emit()
        self.refreshVisible()

    @Property(bool, constant=True)
    def trayAvailable(self):
        return self.tray is not None

    @Property(bool, notify=stateChanged)
    def ready(self):
        return self._ready and not self.quitting

    @Property(bool, notify=stateChanged)
    def stopping(self):
        return self.quitting

    @Property(str, notify=stateChanged)
    def runningJob(self):
        return self._job_name

    @Property(str, notify=stateChanged)
    def liveProgress(self):
        if not self._job_name:
            return ""
        if self._progress is None:
            return guiText("Skanowanie katalogu…")
        return guiText("Pliki: %1 · %2", self._progress.copied, guiSize(self._progress.bytes_copied))

    @Property(bool, notify=autostartChanged)
    def autostartAvailable(self):
        return self._autostart_available

    @Property(bool, notify=autostartChanged)
    def autostartEnabled(self):
        return self._autostart_enabled

    @Slot()
    def refreshAutostart(self):
        """Odczytuje stan skrótu i aktualizuje przełącznik po otwarciu ustawień."""
        try:
            available = sys.platform == "win32" and self._autostart_template.is_file()
            enabled = available and startupShortcut().is_file()
        except OSError as error:
            available = enabled = False
            self.notify(guiDetails(str(error)))
        self._autostart_available = available
        self._autostart_enabled = enabled
        self.autostartChanged.emit()

    @Slot(bool)
    def setAutostart(self, enabled):
        """Kopiuje wzorcowy skrót instalatora atomowo lub usuwa wpis Solis."""
        try:
            if not self._autostart_available:
                return
            shortcut = startupShortcut()
            if enabled:
                contents = self._autostart_template.read_bytes()
                output = QSaveFile(str(shortcut))
                if (not output.open(QIODevice.OpenModeFlag.WriteOnly)
                        or output.write(contents) != len(contents)
                        or not output.commit()):
                    raise OSError(output.errorString())
            else:
                shortcut.unlink(missing_ok=True)
        except OSError as error:
            self.notify(guiText("Nie można zmienić autostartu Solis. %1", guiDetails(str(error))))
        finally:
            self.refreshAutostart()

    @Property(str, notify=messageChanged)
    def message(self):
        return self._message

    def start(self):
        self.worker.start()
        self.timer.start()

    def onWorkerReady(self):
        self._ready = True
        self.stateChanged.emit()

    def replaceData(self, name, value, changed):
        """Emituje aktualizację modelu tylko po zmianie danych widocznych w UI."""
        if getattr(self, name) != value:
            setattr(self, name, value)
            changed.emit()

    def refreshVisible(self):
        if self.window and self.window.isVisible() and not self.quitting:
            self.refresh()

    def refresh(self):
        """Odczytuje zadania, historię oraz 30 dni aktywności w lokalnej strefie czasu."""
        today = date.today()
        first_day = today - timedelta(days=29)
        now = time()
        try:
            jobs = self.store.jobs()
            history = self.store.history()
            rows = self.store.dailyActivity(datetime.combine(first_day, dayTime.min).timestamp())
            runs, files, size = self.store.summary(datetime.combine(today, dayTime.min).timestamp())
        except DATA_ERRORS as error:
            self.notify(guiDetails(str(error)))
            return

        series = {}
        for offset in range(30):
            day = first_day + timedelta(days=offset)
            series[day.isoformat()] = {"label": day.strftime("%d.%m" if self.language == "pl" else "%d/%m"), "bytes": 0, "size": "0 B",
                                       "success": 0, "warning": 0, "failed": 0, "cancelled": 0}
        for row in rows:
            if row["day"] not in series or row["status"] not in STATUS_LABELS:
                continue
            point = series[row["day"]]
            point[row["status"]] = row["runs"]
            if row["status"] in ("success", "warning"):
                point["bytes"] += row["copied_bytes"]
                point["size"] = guiSize(point["bytes"])

        active = [job for job in jobs if not job.paused]
        planned = [job.nextRun for job in active if job.nextRun is not None]
        due = min(planned, default=now)
        next_run = guiText("Brak aktywnych zadań")
        if active:
            waiting = any(job.nextRun is None and job.latest_status != "running" for job in active)
            next_run = guiText("Oczekuje na uruchomienie") if waiting or due <= now else guiDate(due)
        self.replaceData("_jobs", [jobData(job, self._queued, now) for job in jobs], self.jobsChanged)
        self.replaceData("_history", [runData(run) for run in history], self.historyChanged)
        self.replaceData("_activity", list(series.values()), self.activityChanged)
        self.replaceData("_summary", {"runs": runs, "files": files, "size": guiSize(size),
                                      "active": len(active), "paused": len(jobs) - len(active), "next": next_run},
                         self.summaryChanged)

    @Slot(str, int)
    def suggestExclusions(self, source, revision):
        """Zleca skan, zastępując oczekujące żądanie i anulując poprzedni skan."""
        self.cancelExclusionSuggestions()
        self._suggestion_request = source, revision
        self._suggestion_timer.start()
        self.pollExclusionSuggestions()

    @Slot()
    def cancelExclusionSuggestions(self):
        """Odrzuca oczekujące żądanie i wynik anulowanego skanu."""
        self._suggestion_request = None
        if self._suggestion_cancel is not None:
            self._suggestion_cancel.set()
        self._suggestion_timer.stop()

    def pollExclusionSuggestions(self):
        """Przekazuje wynik na wątku GUI i uruchamia najnowsze oczekujące żądanie."""
        if self._suggestion_worker is not None:
            if self._suggestion_worker.is_alive():
                return
            self._suggestion_worker = None
            revision, cancel, names, incomplete = self._suggestion_results.get_nowait()
            if not cancel.is_set():
                self.exclusionSuggestionsReady.emit(revision, names, incomplete)
        if self._suggestion_request is None:
            self._suggestion_timer.stop()
            return
        source, revision = self._suggestion_request
        self._suggestion_request = None
        cancel = self._suggestion_cancel = Event()
        # Wywołanie systemowe na udziale sieciowym może czekać mimo anulowania.
        self._suggestion_worker = Thread(
            target=queueExclusionSuggestions,
            args=(source, revision, cancel, self._suggestion_results),
            daemon=True,
        )
        self._suggestion_worker.start()

    @Slot("QStringList", str, result="QVariantMap")
    def addExclusion(self, names, name):
        """Uzupełnia roboczą listę nazw formularza bez zapisu w bazie."""
        try:
            updated = normalizeExclusions([*names, name])
        except ValueError as error:
            return {"error": guiDetails(str(error))}
        if len(updated) == len(names):
            return {"error": guiText("Ta nazwa jest już na liście.")}
        return {"names": list(updated)}

    @Slot(str, str, str, str, int, "QStringList", result=str)
    def saveJob(self, job_id, name, source, destination, interval, excluded_names):
        """Zwraca błąd do formularza. Pusty wynik oznacza przyjęcie zadania przez bazę."""
        try:
            source, destination = preparePaths(source, destination)
            name = name.strip() or Path(source).name or source
            self.store.saveJob(name, source, destination, interval, int(job_id) if job_id else None,
                               excluded_names=excluded_names)
        except DATA_ERRORS as error:
            return guiDetails(str(error))
        self.worker.wakeup.set()
        self.refresh()
        return ""

    @Slot(str, result=str)
    def chooseFolder(self, path):
        """Otwiera systemowy wybór katalogu, również gdy pole zawiera ręcznie wpisaną ścieżkę."""
        return QFileDialog.getExistingDirectory(None, guiText("Wybierz katalog"), path)

    @Slot(str, result=str)
    def chooseFile(self, path):
        """Otwiera systemowy wybór jednego pliku źródłowego."""
        selected, _ = QFileDialog.getOpenFileName(None, guiText("Wybierz plik źródłowy"), path)
        return selected

    @Slot(str)
    def openFolder(self, path):
        location = Path(path)
        if location.is_file():
            location = location.parent
        if not QDesktopServices.openUrl(QUrl.fromLocalFile(str(location))):
            self.notify(guiText("Nie można otworzyć tego katalogu w Eksploratorze."))

    @Slot(str, bool)
    def setPaused(self, job_id, paused):
        try:
            self.store.setPaused(int(job_id), paused)
        except DATA_ERRORS as error:
            self.notify(guiDetails(str(error)))
            return
        self.worker.wakeup.set()
        self.refresh()

    @Slot(str, result=bool)
    def removeJob(self, job_id):
        try:
            self.store.removeJob(int(job_id))
        except DATA_ERRORS as error:
            self.notify(guiDetails(str(error)))
            return False
        self.refresh()
        self.notify(guiText("Usunięto konfigurację zadania."))
        return True

    @Slot(str)
    def requestRun(self, job_id):
        job = next((item for item in self._jobs if item["id"] == job_id), None)
        if not self.ready or job is None or job["busy"]:
            return
        self._queued.add(int(job_id))
        self.worker.enqueue(int(job_id))
        self.refresh()
        self.notify(guiText("Dodano do kolejki · %1", job["name"]))

    @Slot()
    def clearMessage(self):
        self.notify("")

    def notify(self, message):
        self.replaceData("_message", message, self.messageChanged)

    def onStarted(self, job):
        self._job_name = job.name
        self._progress = None
        self.stateChanged.emit()
        self.refreshVisible()

    def onProgress(self, progress):
        self._progress = progress
        self.stateChanged.emit()

    def onCompleted(self, job_id, result):
        self._queued.discard(job_id)
        if result is not None:
            name = self._job_name or f"#{job_id}"
            self._job_name = ""
            self._progress = None
            self.stateChanged.emit()
            if self.tray and not (self.window and self.window.isVisible()) and not self.quitting and result.status == "failed":
                self.tray.showMessage(guiText("Błąd kopii zapasowej"), guiText("%1. Szczegóły w historii %2.", name, APP_NAME),
                                      QSystemTrayIcon.MessageIcon.Warning)
        self.refreshVisible()

    def onWorkerError(self, message):
        self.notify(guiText("Harmonogram zatrzymany. %1", guiDetails(message)))

    def onTray(self, reason):
        if reason in (QSystemTrayIcon.ActivationReason.Trigger, QSystemTrayIcon.ActivationReason.DoubleClick):
            self.reveal()

    def reveal(self):
        """Ładuje silnik QML dopiero po otwarciu okna i przywraca je z zasobnika."""
        if self.quitting:
            return
        self.refresh()
        if self.window is None:
            from PySide6.QtQml import QQmlApplicationEngine
            from PySide6.QtQuick import QQuickWindow
            from PySide6.QtQuickControls2 import QQuickStyle

            if QQuickStyle.name() != "Basic":
                QQuickStyle.setStyle("Basic")
            # Natywne rysowanie pozwala dopasować drobny tekst do siatki pikseli ekranu.
            QQuickWindow.setTextRenderType(QQuickWindow.TextRenderType.NativeTextRendering)
            self.engine = QQmlApplicationEngine(self)
            self.engine.setInitialProperties({
                "backend": self, "appName": APP_NAME, "appVersion": __version__,
                "brandUrl": QUrl.fromLocalFile(str(ICON.with_suffix(".png"))),
            })
            self.engine.load(QUrl.fromLocalFile(str(Path(__file__).with_name("qml") / "Main.qml")))
            roots = self.engine.rootObjects()
            if not roots or not isinstance(roots[0], QQuickWindow):
                QMessageBox.critical(None, APP_NAME, guiText("Nie można wczytać okna aplikacji %1.", APP_NAME))
                self.shutdown()
                return
            self.window = roots[0]
        if self.window.windowState() == Qt.WindowState.WindowMinimized:
            self.window.showNormal()
        else:
            self.window.show()
        self.window.raise_()
        self.window.requestActivate()

    @Slot()
    def shutdown(self):
        """Zatrzymuje wykonawcę przed zamknięciem aplikacji."""
        if self.quitting:
            return
        self.quitting = True
        self.timer.stop()
        self.stateChanged.emit()
        if self.worker.isRunning():
            self.worker.stop()
        else:
            QApplication.instance().quit()

    def onWorkerFinished(self):
        self._ready = False
        self._job_name = ""
        self._progress = None
        self._queued.clear()
        self.stateChanged.emit()
        if self.quitting:
            QApplication.instance().quit()
        else:
            self.refreshVisible()

    def dispose(self):
        """Zwalnia scenę QML przed zniszczeniem obiektu udostępnionego jej jako backend."""
        self.timer.stop()
        self.cancelExclusionSuggestions()
        self.worker.stop()
        self.worker.wait()
        if self.tray:
            self.tray.hide()
        if self.engine:
            self.window = None
            self.engine.deleteLater()
            QCoreApplication.sendPostedEvents(self.engine, QEvent.Type.DeferredDelete)
            self.engine = None
        if self._owns_language:
            self._language.close()


def configureApp(app):
    """Ustawia wygląd systemowych powierzchni i przewidywalny styl kontrolek Qt Quick."""
    app.setApplicationName(APP_NAME)
    app.setQuitOnLastWindowClosed(False)
    app.styleHints().setColorScheme(Qt.ColorScheme.Dark)
    for weight in ("Regular", "SemiBold", "Bold"):
        QFontDatabase.addApplicationFont(str(ASSETS / "fonts" / "inter" / f"Inter-{weight}.ttf"))
    font = app.font()
    font.setFamily("Inter")
    app.setFont(font)
    qt_bin = Path(PySide6.__file__).resolve().parent
    if sys.platform == "win32" and (qt_bin / "Qt6Core.dll").is_file():
        # Wtyczki QML są ładowane później niż rozszerzenia Pythona i potrzebują ścieżki do bibliotek koła PySide6.
        app.qml_dll_directory = os.add_dll_directory(str(qt_bin))
    icon = QIcon(str(ICON))
    app.setWindowIcon(icon)
    return icon


def launch(start_hidden=False):
    """Uruchamia zasobnik, blokadę kopiowania i IPC do przywrócenia pierwszego okna."""
    app = QApplication([sys.argv[0]])
    icon = configureApp(app)
    directory = dataDirectory().resolve()
    name = f"{APP_NAME}-" + sha256(str(directory).casefold().encode()).hexdigest()[:20]
    socket = QLocalSocket()
    socket.connectToServer(name)
    if socket.waitForConnected(300):
        socket.disconnectFromServer()
        return 0

    language = None
    try:
        store = Store(directory)
        language = DesktopLanguage(directory)
        with executionLock(directory):
            store.recoverRuns()
            server = QLocalServer(app)
            server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
            if not server.listen(name):
                raise StoreError(server.errorString())
            desktop = Desktop(store, icon, app, language=language)

            def showExisting():
                while server.hasPendingConnections():
                    client = server.nextPendingConnection()
                    client.disconnectFromServer()
                    client.deleteLater()
                desktop.reveal()

            server.newConnection.connect(showExisting)
            app.aboutToQuit.connect(desktop.worker.stop)
            desktop.start()
            try:
                if not start_hidden or desktop.tray is None:
                    desktop.reveal()
                return app.exec()
            finally:
                desktop.dispose()
                server.close()
    except DATA_ERRORS as error:
        message = guiText("Nie można uruchomić aplikacji %1.", APP_NAME) if language else f"Could not start {APP_NAME}."
        QMessageBox.critical(None, APP_NAME, message + "\n\n" + guiDetails(str(error)))
        return 1
    finally:
        if language:
            language.close()
