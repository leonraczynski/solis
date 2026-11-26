"""Buduje dystrybucję Solis ze zainstalowanej Nuitki, MSVC i Inno Setup."""

import argparse
from hashlib import file_digest
from importlib.util import find_spec
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys


PACKAGING = Path(__file__).resolve().parent
PROJECT = PACKAGING.parents[1]
EXTRA_QML_STYLES = ("FluentWinUI3", "Fusion", "Imagine", "Material", "Universal", "Windows")


def removeExtraQtStyles(bundle):
    """Usuwa z paczki opcjonalne style Qt Quick Controls zbierane przez Nuitkę."""
    bundle = bundle.absolute()
    if bundle.resolve(strict=True) != bundle:
        raise ValueError(f"Nieoczekiwane przekierowanie paczki: {bundle}")
    controls = bundle / "PySide6" / "qml" / "QtQuick" / "Controls"
    if not (controls / "Basic" / "qmldir").is_file():
        raise FileNotFoundError("W paczce brakuje modułu stylu Basic.")
    for style in EXTRA_QML_STYLES:
        directory = controls / style
        if directory.exists():
            if directory.resolve() != directory:
                raise ValueError(f"Nieoczekiwane przekierowanie katalogu: {directory}")
            shutil.rmtree(directory)
        for library in bundle.glob(f"qt6quickcontrols2{style.lower()}*.dll"):
            library.unlink()


def build(args):
    """Kompiluje aplikację i opcjonalnie podpisuje ją oraz pakuje do instalatora."""
    if sys.platform != "win32" or struct.calcsize("P") != 8:
        raise ValueError("Wymagany jest 64-bitowy Python na Windowsie.")
    if not find_spec("nuitka") or not find_spec("PySide6") or not find_spec("PySide6.QtQuick"):
        raise ValueError("Uruchom skrypt w Pythonie z zainstalowanymi PySide6 (Qt Quick) i Nuitką.")

    iscc = shutil.which(args.iscc) if not args.skip_installer else None
    if not args.skip_installer and not iscc:
        raise ValueError("Nie znaleziono ISCC.exe. Wskaż go przez --iscc.")
    sign_tool = None
    if args.certificate_thumbprint:
        if not re.fullmatch(r"[0-9a-fA-F]{40}", args.certificate_thumbprint):
            raise ValueError("Odcisk certyfikatu musi zawierać 40 znaków w formacie szesnastkowym.")
        if not args.timestamp_url or not re.fullmatch(r"https?://[A-Za-z0-9./:-]+", args.timestamp_url):
            raise ValueError("Podaj adres serwera RFC 3161 przez --timestamp-url.")
        sign_tool = shutil.which(args.sign_tool)
        if not sign_tool:
            raise ValueError("Nie znaleziono signtool.exe. Wskaż go przez --sign-tool.")

    version = subprocess.check_output(
        [sys.executable, "-B", "-c", "from solis import __version__; print(__version__)"],
        cwd=PROJECT, text=True,
    ).strip()
    work = PROJECT / "build" / "windows"
    release = work / "releases" / f"Solis-{version}"
    notes = PACKAGING / "release-notes" / f"{version}.md"
    if not args.skip_installer and not notes.is_file():
        raise FileNotFoundError(f"Brak opisu zmian wydania {version}: {notes}")
    work.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        sys.executable, "-B", "-m", "nuitka",
        "--mode=standalone", "--msvc=latest", "--enable-plugin=pyside6", "--include-qt-plugins=sensible,qml",
        "--windows-console-mode=disable", "--windows-icon-from-ico=assets/icons/solis.ico",
        "--include-data-files=assets/icons/solis.ico=assets/icons/solis.ico",
        "--include-data-files=assets/icons/solis.png=assets/icons/solis.png",
        "--include-data-dir=assets/fonts/inter=assets/fonts/inter",
        "--include-data-dir=solis/qml=solis/qml",
        "--include-data-files=solis/i18n/solis_en.qm=solis/i18n/solis_en.qm",
        "--include-data-files=LICENSE=LICENSE",
        "--include-data-files=README.md=README.md",
        "--include-data-dir=docs=docs",
        "--product-name=Solis", "--file-description=Solis", "--company-name=Leon Raczyński",
        f"--file-version={version}", f"--product-version={version}",
        f"--output-dir={work}", "--output-filename=Solis.exe", "main.py",
    ], cwd=PROJECT, check=True)

    bundle = work / "main.dist"
    application = bundle / "Solis.exe"
    if not application.is_file():
        raise FileNotFoundError(application)
    removeExtraQtStyles(bundle)
    installer_options = ["/Q", f"/DAppVersion={version}", f"/DBundleDir={bundle}", f"/O{release}"]
    if sign_tool:
        sign_args = ["sign", "/sha1", args.certificate_thumbprint, "/fd", "SHA256",
                     "/tr", args.timestamp_url, "/td", "SHA256"]
        subprocess.run([sign_tool, *sign_args, str(application)], check=True)
        command = " ".join([f"$q{sign_tool.replace('$', '$$')}$q", *sign_args, "$f"])
        installer_options.extend(["/DSignBuild", f"/SSolisRelease={command}"])

    if args.skip_installer:
        print(application)
        return
    release.mkdir(parents=True, exist_ok=True)
    subprocess.run([iscc, *installer_options, str(PACKAGING / "Solis.iss")], check=True)
    installer = release / f"Solis-{version}-Setup.exe"
    with installer.open("rb") as artifact:
        digest = file_digest(artifact, "sha256").hexdigest()
    shutil.copyfile(notes, release / "changelog.md")
    print(f"{installer}\nSHA256 {digest}")


def main():
    parser = argparse.ArgumentParser(description="Buduje Solis dla Windows.")
    parser.add_argument("--iscc", default="ISCC.exe", help="ścieżka do kompilatora Inno Setup")
    parser.add_argument("--skip-installer", action="store_true", help="buduje tylko katalog standalone")
    parser.add_argument("--certificate-thumbprint", help="odcisk certyfikatu podpisywania kodu")
    parser.add_argument("--timestamp-url", help="adres serwera RFC 3161")
    parser.add_argument("--sign-tool", default="signtool.exe", help="ścieżka do programu SignTool")
    try:
        build(parser.parse_args())
    except (OSError, subprocess.CalledProcessError, ValueError) as error:
        print(f"Błąd: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
