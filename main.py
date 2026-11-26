"""Punkt wejścia Solis. Windows domyślnie otwiera okno, Linux konsolę."""

import sys


def main():
    if sys.platform == "win32" and sys.argv[1:] in ([], ["--tray"]):
        from solis.gui import launch

        return launch(start_hidden="--tray" in sys.argv)

    from solis.cli import main as cliMain

    return cliMain()


if __name__ == "__main__":
    raise SystemExit(main())
