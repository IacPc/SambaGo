#!/usr/bin/env python3
"""Seeds the SMB test dataset from section 10.3 of the spec.

Everything here is generated, never downloaded, so the matrix is reproducible
and carries no third-party content. Files that need ffmpeg, exiftool or PIL are
skipped with a clear note when the tool is missing, rather than being faked:
a zero-byte 'MP4' would make a playback test pass for the wrong reason.

Run via ./up.sh, or directly:
    python3 -I seed_dataset.py --root ./data
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import unicodedata
from pathlib import Path

SPARSE_FILE_BYTES = 5 * 1024 * 1024 * 1024  # 5 GiB, to exercise 64-bit offsets
BIG_FOLDER_COUNT = 10_000


def have(tool: str) -> bool:
    return shutil.which(tool) is not None


def run(cmd: list[str]) -> bool:
    try:
        subprocess.run(
            cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
        return True
    except (subprocess.CalledProcessError, FileNotFoundError):
        return False


def write_pattern(path: Path, size: int) -> None:
    """A position-dependent pattern, so a ranged read can be checked for
    the *right* bytes rather than merely the right number of them."""
    path.parent.mkdir(parents=True, exist_ok=True)
    chunk = bytes(i % 251 for i in range(65536))
    with path.open("wb") as f:
        written = 0
        while written < size:
            take = min(len(chunk), size - written)
            f.write(chunk[:take])
            written += take


def seed_unicode(root: Path, notes: list[str]) -> None:
    """Accents in both NFC and NFD, emoji, and awkward punctuation."""
    d = root / "unicode"
    d.mkdir(parents=True, exist_ok=True)

    precomposed = unicodedata.normalize("NFC", "città.txt")
    decomposed = unicodedata.normalize("NFD", "città-nfd.txt")

    names = [
        precomposed,
        decomposed,              # what a macOS server hands out
        "film \U0001F3AC.txt",   # emoji (astral plane)
        "with spaces.txt",
        "hash#name.txt",
        "percent%name.txt",
        "100% done.txt",
        "plus+equals=.txt",
        "o'brien.txt",
        "ümlaut.txt",
        "日本語.txt",   # CJK
        "العربية.txt",  # RTL
    ]
    for name in names:
        (d / name).write_text(f"content of {name}\n", encoding="utf-8")

    # '?' is illegal in an SMB filename (MS-FSCC), but a Linux-backed share can
    # hold one, so the app must list it and then refuse to open it with a clear
    # error rather than crashing. Created separately because it can fail.
    try:
        (d / "question?mark.txt").write_text("illegal on SMB\n", encoding="utf-8")
        notes.append("unicode/question?mark.txt created (illegal SMB name, on purpose)")
    except OSError as e:
        notes.append(f"could not create a '?' name on this filesystem: {e}")


def seed_big_folder(root: Path, notes: list[str]) -> None:
    d = root / "bigfolder"
    d.mkdir(parents=True, exist_ok=True)
    existing = sum(1 for _ in d.iterdir())
    if existing >= BIG_FOLDER_COUNT:
        notes.append(f"bigfolder already has {existing} entries")
        return
    for i in range(BIG_FOLDER_COUNT):
        p = d / f"file_{i:05d}.txt"
        if not p.exists():
            p.write_text(f"{i}\n", encoding="utf-8")
    notes.append(f"bigfolder: {BIG_FOLDER_COUNT} files")


def seed_sparse(root: Path, notes: list[str]) -> None:
    """A 5 GiB sparse file: tests 64-bit offsets without using 5 GiB of disk."""
    p = root / "large" / "sparse-5GiB.bin"
    p.parent.mkdir(parents=True, exist_ok=True)
    if p.exists() and p.stat().st_size == SPARSE_FILE_BYTES:
        notes.append("sparse-5GiB.bin already present")
        return
    with p.open("wb") as f:
        f.truncate(SPARSE_FILE_BYTES)
    # Put a known pattern at the very end, past the 32-bit boundary, so a read
    # there proves large offsets really work.
    with p.open("r+b") as f:
        f.seek(SPARSE_FILE_BYTES - 16)
        f.write(b"ENDOFSPARSEFILE1")
    notes.append("sparse-5GiB.bin: 5 GiB sparse, marker 'ENDOFSPARSEFILE1' in the last 16 bytes")


def seed_media(root: Path, notes: list[str]) -> None:
    d = root / "media"
    d.mkdir(parents=True, exist_ok=True)
    if not have("ffmpeg"):
        notes.append("SKIPPED all media files: ffmpeg is not installed")
        return

    common = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", "testsrc=size=640x360:rate=25:duration=10",
        "-f", "lavfi", "-i", "sine=frequency=440:duration=10",
    ]

    # MP4 with the moov atom at the END -- the layout that makes a player seek
    # to the tail before it can start (section 4.4.1).
    if run(common + ["-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac",
                     str(d / "moov-at-end.mp4")]):
        notes.append("moov-at-end.mp4")
    else:
        notes.append("FAILED moov-at-end.mp4")

    # The same clip with faststart, i.e. moov moved to the front.
    if run(common + ["-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac",
                     "-movflags", "+faststart", str(d / "faststart.mp4")]):
        notes.append("faststart.mp4")
    else:
        notes.append("FAILED faststart.mp4")

    # MKV, plus the sidecar subtitles the finder must match, including the
    # language-tagged variants.
    if run(common + ["-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac",
                     str(d / "with-subs.mkv")]):
        notes.append("with-subs.mkv")
        srt = (
            "1\n00:00:00,000 --> 00:00:03,000\nFirst subtitle\n\n"
            "2\n00:00:03,000 --> 00:00:06,000\nSecond subtitle\n\n"
        )
        (d / "with-subs.srt").write_text(srt, encoding="utf-8")
        (d / "with-subs.it.srt").write_text(srt, encoding="utf-8")
        (d / "with-subs.eng.srt").write_text(srt, encoding="utf-8")
        notes.append("with-subs .srt, .it.srt, .eng.srt sidecars")
    else:
        notes.append("FAILED with-subs.mkv")

    # A 4K HEVC clip for the manual QA matrix in section 10.5.
    if run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi",
            "-i", "testsrc=size=3840x2160:rate=24:duration=5",
            "-c:v", "libx265", "-preset", "ultrafast", "-tag:v", "hvc1",
            str(d / "4k-hevc.mp4")]):
        notes.append("4k-hevc.mp4")
    else:
        notes.append("SKIPPED 4k-hevc.mp4 (no libx265 in this ffmpeg)")


def seed_images(root: Path, notes: list[str]) -> None:
    d = root / "images"
    d.mkdir(parents=True, exist_ok=True)
    try:
        from PIL import Image  # noqa: PLC0415
    except ImportError:
        notes.append("SKIPPED images: PIL is not installed")
        return

    img = Image.new("RGB", (2000, 1500))
    for x in range(0, 2000, 100):
        for y in range(0, 1500, 100):
            for i in range(100):
                for j in range(100):
                    if x + i < 2000 and y + j < 1500:
                        img.putpixel((x + i, y + j), ((x // 100) * 20 % 256,
                                                      (y // 100) * 20 % 256, 128))
    plain = d / "photo.jpg"
    img.save(plain, "JPEG", quality=85)
    notes.append("photo.jpg (2000x1500)")

    # A JPEG carrying an embedded EXIF thumbnail: section 4.2 wants the
    # thumbnail read from the first 64-128 KiB rather than the whole file.
    with_thumb = d / "photo-exif-thumb.jpg"
    shutil.copy(plain, with_thumb)
    if have("exiftool"):
        thumb = d / "_thumb.jpg"
        img.copy().resize((160, 120)).save(thumb, "JPEG", quality=70)
        if run(["exiftool", "-overwrite_original",
                f"-ThumbnailImage<={thumb}",
                "-Orientation=6", "-n", str(with_thumb)]):
            notes.append("photo-exif-thumb.jpg (EXIF thumbnail + orientation 6)")
        else:
            notes.append("FAILED to embed an EXIF thumbnail")
        thumb.unlink(missing_ok=True)
    else:
        notes.append("SKIPPED the EXIF thumbnail: exiftool is not installed")

    # HEIC, which only some platforms can decode.
    if have("ffmpeg") and run(["ffmpeg", "-y", "-loglevel", "error",
                               "-i", str(plain), str(d / "photo.heic")]):
        notes.append("photo.heic")
    else:
        notes.append("SKIPPED photo.heic (this ffmpeg cannot write HEIC)")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--skip-big", action="store_true",
                        help="skip the 10,000-file folder and the 5 GiB file")
    args = parser.parse_args()

    notes: list[str] = []
    # Every share gets the same tree, so a test can pick whichever security
    # posture it wants without a different dataset.
    for share in ("public", "private", "signed", "encrypted"):
        base = args.root / share
        base.mkdir(parents=True, exist_ok=True)
        (base / "hello.txt").write_text("hello from the SambaGo test server\n",
                                        encoding="utf-8")
        write_pattern(base / "pattern-1MiB.bin", 1024 * 1024)

    # Big enough that a download cannot finish inside one SMB chunk, which is
    # what lets the resume test cancel one part-way on purpose instead of
    # racing the loopback link. Lives only in `public`, like the other
    # expensive fixtures.
    write_pattern(args.root / "public" / "pattern-32MiB.bin", 32 * 1024 * 1024)

    # The expensive parts live only in `public`, to keep seeding quick.
    public = args.root / "public"
    seed_unicode(public, notes)
    seed_media(public, notes)
    seed_images(public, notes)
    if not args.skip_big:
        seed_big_folder(public, notes)
        seed_sparse(public, notes)
    else:
        notes.append("skipped the big folder and the sparse file (--skip-big)")

    # A hidden file and a read-only one, for the browser's toggles.
    (public / ".hidden-file.txt").write_text("hidden\n", encoding="utf-8")
    ro = public / "readonly.txt"
    # Seeding has to be repeatable. A previous run left this file at 0444, so
    # writing it again fails with EPERM unless the mode is restored first.
    if ro.exists():
        os.chmod(ro, 0o644)
    ro.write_text("read only\n", encoding="utf-8")
    os.chmod(ro, 0o444)

    print("Seeded", args.root)
    for note in notes:
        print(" -", note)
    return 0


if __name__ == "__main__":
    sys.exit(main())
