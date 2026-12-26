"""Safe, scriptable workflows for Incus research instances."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Sequence


def run(
    command: Sequence[str],
    *,
    capture: bool = False,
    stdin=None,
    stdout=None,
) -> subprocess.CompletedProcess:
    print("+", " ".join(command), file=sys.stderr)
    try:
        return subprocess.run(
            command,
            check=True,
            text=capture,
            stdin=stdin,
            stdout=subprocess.PIPE if capture else stdout,
            stderr=subprocess.PIPE if capture else None,
        )
    except subprocess.CalledProcessError as error:
        detail = (error.stderr or "").strip()
        message = f"{' '.join(command)} failed with exit code {error.returncode}"
        if detail:
            message += f": {detail}"
        raise RuntimeError(message) from error


def incus(*arguments: str, capture: bool = False, stdin=None, stdout=None):
    return run(["incus", *arguments], capture=capture, stdin=stdin, stdout=stdout)


def instance_running(instance: str) -> bool:
    result = incus("list", instance, "--format", "json", capture=True)
    entries = json.loads(result.stdout)
    if len(entries) != 1:
        raise RuntimeError(f"Expected one Incus instance named {instance!r}")
    return entries[0].get("status", "").upper() == "RUNNING"


def stop_for_operation(instance: str) -> bool:
    was_running = instance_running(instance)
    if was_running:
        incus("stop", instance)
    return was_running


def restore_running_state(instance: str, was_running: bool) -> None:
    if was_running:
        incus("start", instance)


def default_backup_path(instance: str) -> Path:
    timestamp = dt.datetime.now(dt.UTC).strftime("%Y%m%dT%H%M%SZ")
    return (
        Path.home()
        / ".local"
        / "state"
        / "incusdo"
        / "backups"
        / f"{instance}-{timestamp}.tar"
    )


def backup_instance(instance: str, output: Path) -> Path:
    output = output.expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        raise FileExistsError(f"Backup already exists: {output}")

    was_running = stop_for_operation(instance)
    try:
        incus("export", instance, str(output), "--instance-only")
    finally:
        restore_running_state(instance, was_running)
    print(output)
    return output


def home_data_archive(instance: str, user: str, output) -> None:
    # Keep mutable workspace state, not Home Manager-generated symlinks.
    paths = ["src", ".local", ".config/just-agda"]
    command = [
        "/run/current-system/sw/bin/tar",
        "-C",
        f"/home/{user}",
        "-czf",
        "-",
        *paths,
    ]
    incus_exec = ["incus", "exec", instance, "--", *command]
    run(incus_exec, stdout=output)


def restore_home_data(instance: str, user: str, archive) -> None:
    command = [
        "incus",
        "exec",
        instance,
        "--",
        "/run/current-system/sw/bin/tar",
        "-C",
        f"/home/{user}",
        "-xzf",
        "-",
    ]
    run(command, stdin=archive)
    incus(
        "exec",
        instance,
        "--",
        "/run/current-system/sw/bin/chown",
        "-R",
        f"{user}:{user}",
        f"/home/{user}/src",
        f"/home/{user}/.local",
        f"/home/{user}/.config/just-agda",
    )


def update_instance(
    image: str,
    instance: str,
    *,
    user: str,
    backup_path: Path | None,
    yes: bool,
) -> int:
    if not yes:
        raise RuntimeError("update replaces the instance root disk; pass --yes")

    backup_path = backup_path or default_backup_path(instance)
    backup_path = backup_path.expanduser().resolve()
    backup_path.parent.mkdir(parents=True, exist_ok=True)
    if backup_path.exists():
        raise FileExistsError(f"Backup already exists: {backup_path}")
    was_running = instance_running(instance)
    with tempfile.NamedTemporaryFile(
        prefix=f"{instance}-home-",
        suffix=".tar.gz",
        delete=False,
    ) as home_file:
        home_archive = Path(home_file.name)
        temporarily_started = not was_running
        if temporarily_started:
            incus("start", instance)
        try:
            with home_archive.open("wb") as archive:
                home_data_archive(instance, user, archive)
        finally:
            if temporarily_started:
                incus("stop", instance)
        if was_running:
            incus("stop", instance)
        try:
            incus("export", instance, str(backup_path), "--instance-only")
            incus("rebuild", image, instance)
        except Exception:
            if was_running:
                incus("start", instance)
            raise

    try:
        # Incus exec requires a running instance for the restore.
        incus("start", instance)
        with home_archive.open("rb") as archive:
            restore_home_data(instance, user, archive)
    finally:
        if not was_running:
            incus("stop", instance)
        home_archive.unlink(missing_ok=True)

    print(f"Updated {instance} from {image}; backup: {backup_path}")
    return 0


def recover_instance(
    backup: Path,
    instance: str,
    *,
    user: str,
) -> int:
    backup = backup.expanduser().resolve()
    if not backup.is_file():
        raise FileNotFoundError(f"Backup not found: {backup}")

    recovery = f"{instance}-recovery-{os.getpid()}"
    was_running = instance_running(instance)
    if was_running:
        incus("stop", instance)

    imported = False
    recovery_running = False
    archive_fd, archive_name = tempfile.mkstemp(
        prefix=f"{instance}-recover-", suffix=".tar.gz"
    )
    os.close(archive_fd)
    archive = Path(archive_name)
    try:
        incus("import", str(backup), recovery)
        imported = True
        incus("start", recovery)
        recovery_running = True
        with archive.open("wb") as output:
            home_data_archive(recovery, user, output)
        incus("stop", recovery)
        recovery_running = False

        incus("start", instance)
        try:
            with archive.open("rb") as source:
                restore_home_data(instance, user, source)
        finally:
            if not was_running:
                incus("stop", instance)

        incus("delete", recovery)
        imported = False
        print(f"Recovered {instance} from {backup}")
        return 0
    finally:
        archive.unlink(missing_ok=True)
        if recovery_running:
            incus("stop", recovery)
        if imported:
            print(
                f"Recovery instance retained for inspection: {recovery}",
                file=sys.stderr,
            )
        elif was_running and not instance_running(instance):
            incus("start", instance)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="incusdo",
        description="Porcelain workflows for Incus research instances.",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    backup = subparsers.add_parser("backup", help="Export a consistent instance backup")
    backup.add_argument("instance")
    backup.add_argument("-o", "--output", type=Path)

    restore = subparsers.add_parser("restore", help="Import an instance backup")
    restore.add_argument("backup", type=Path)
    restore.add_argument("instance", nargs="?")
    restore.add_argument("-s", "--storage", default=None)

    recover = subparsers.add_parser(
        "recover",
        help="Restore mutable workspace data from a full backup",
    )
    recover.add_argument("backup", type=Path)
    recover.add_argument("instance")
    recover.add_argument("--user", default="cdo")

    update = subparsers.add_parser(
        "update",
        help="Rebuild an instance from an image while preserving workspace data",
    )
    update.add_argument("image")
    update.add_argument("instance")
    update.add_argument("--user", default="cdo")
    update.add_argument("-o", "--backup", type=Path, dest="backup_path")
    update.add_argument("--yes", action="store_true", help="Confirm root-disk replacement")

    return parser


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    try:
        if args.command == "backup":
            backup_instance(args.instance, args.output or default_backup_path(args.instance))
        elif args.command == "restore":
            command = ["import", str(args.backup)]
            if args.instance:
                command.append(args.instance)
            if args.storage:
                command.extend(["--storage", args.storage])
            incus(*command)
        elif args.command == "recover":
            return recover_instance(args.backup, args.instance, user=args.user)
        elif args.command == "update":
            return update_instance(
                args.image,
                args.instance,
                user=args.user,
                backup_path=args.backup_path,
                yes=args.yes,
            )
    except (FileExistsError, RuntimeError, json.JSONDecodeError, OSError) as error:
        print(f"incusdo: {error}", file=sys.stderr)
        return getattr(error, "returncode", 1) or 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
