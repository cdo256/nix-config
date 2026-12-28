"""Safe, scriptable workflows for Incus research instances."""

from __future__ import annotations

import argparse
import copy
import datetime as dt
import getpass
import hashlib
import json
import os
import shlex
import subprocess
import sys
import tarfile
import tempfile
import time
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


def guest_user_exists(instance: str, username: str) -> bool:
    try:
        incus(
            "exec",
            instance,
            "--",
            "/run/current-system/sw/bin/id",
            "-u",
            username,
            capture=True,
        )
        return True
    except RuntimeError:
        return False


def select_guest_user(instance: str, username: str | None) -> str:
    if username:
        if not guest_user_exists(instance, username):
            raise RuntimeError(f"User {username!r} does not exist in {instance!r}")
        return username

    current_user = os.environ.get("SUDO_USER") or getpass.getuser()
    if guest_user_exists(instance, current_user):
        return current_user
    return "root"


def run_in_instance(
    instance: str,
    command: Sequence[str],
    *,
    shell: str | None = None,
    username: str | None = None,
) -> int:
    if shell is None and not command:
        raise RuntimeError("run requires a command or --shell")
    user = select_guest_user(instance, username)
    shell_command = shell or f"exec {shlex.join(command)}"
    incus(
        "exec",
        instance,
        "--",
        "/run/current-system/sw/bin/su",
        "-",
        user,
        "-s",
        "/run/current-system/sw/bin/bash",
        "-c",
        shell_command,
    )
    return 0


def enter_instance(instance: str, username: str | None = None) -> int:
    user = select_guest_user(instance, username)
    incus(
        "exec",
        instance,
        "--",
        "/run/current-system/sw/bin/su",
        "-",
        user,
    )
    return 0


def build_incus_image(alias: str, output: Path, *, replace: bool) -> int:
    # Do not resolve symlinks: Nix's --out-link commonly points at a store
    # path, but the link itself must remain outside /nix/store.
    output = Path(os.path.abspath(output.expanduser()))
    alias_exists = True
    try:
        incus("image", "info", alias, capture=True)
    except RuntimeError:
        alias_exists = False
    if alias_exists and not replace:
        raise RuntimeError(
            f"Refusing to replace existing Incus image alias {alias!r}; "
            "pass --replace to confirm"
        )

    build_command = [
        "nix",
        "build",
        ".#nix-dev",
        "--out-link",
        str(output),
        "--no-write-lock-file",
    ]
    build_user = os.environ.get("SUDO_USER")
    if build_user and build_user != "root":
        build_command = ["sudo", "-u", build_user, "-H", *build_command]
    run(build_command)

    metadata = output / "metadata.tar.xz"
    rootfs = output / "rootfs.tar.xz"
    if not metadata.is_file() or not rootfs.is_file():
        raise FileNotFoundError(
            f"Image build did not produce {metadata} and {rootfs}"
        )

    if alias_exists:
        incus("image", "alias", "delete", alias)

    # The old alias was deleted above. Importing without --reuse also lets us
    # handle an identical fingerprint that is already stored under another
    # alias.
    import_command = ["image", "import", str(metadata), str(rootfs), "--alias", alias]
    try:
        incus(*import_command)
    except RuntimeError as error:
        if "same fingerprint already exists" not in str(error).lower():
            raise
        digest = hashlib.sha256()
        for archive in (metadata, rootfs):
            with archive.open("rb") as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(chunk)
        incus("image", "alias", "create", alias, digest.hexdigest())
    info = incus("image", "info", alias, capture=True)
    print(info.stdout, end="")
    return 0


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


def wait_for_guest_tar(instance: str, timeout: float = 60) -> None:
    deadline = time.monotonic() + timeout
    last_error = None
    while time.monotonic() < deadline:
        try:
            incus(
                "exec",
                instance,
                "--",
                "/run/current-system/sw/bin/tar",
                "--version",
                capture=True,
            )
            return
        except RuntimeError as error:
            last_error = error
            time.sleep(1)
    raise RuntimeError(f"guest did not become ready for restore: {last_error}")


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
        wait_for_guest_tar(instance)
        with home_archive.open("rb") as archive:
            restore_home_data(instance, user, archive)
    finally:
        if not was_running:
            incus("stop", instance)
        home_archive.unlink(missing_ok=True)

    print(f"Updated {instance} from {image}; backup: {backup_path}")
    return 0


def restore_home_from_backup(backup: Path, instance: str, user: str) -> None:
    home_prefix = f"backup/container/rootfs/home/{user}/"
    prefixes = [
        f"{home_prefix}src",
        f"{home_prefix}.local",
        f"{home_prefix}.config/just-agda",
    ]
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
    print("+", " ".join(command), file=sys.stderr)
    process = subprocess.Popen(command, stdin=subprocess.PIPE)
    matched = set()
    try:
        with tarfile.open(backup, "r:*") as source:
            with tarfile.open(fileobj=process.stdin, mode="w|gz") as output:
                for original in source:
                    prefix = next(
                        (
                            candidate
                            for candidate in prefixes
                            if original.name == candidate
                            or original.name.startswith(candidate + "/")
                        ),
                        None,
                    )
                    if prefix is None:
                        continue
                    relative = original.name[len(home_prefix) :]
                    member = copy.copy(original)
                    member.name = relative
                    if member.isfile():
                        source_file = source.extractfile(original)
                        if source_file is None:
                            continue
                        with source_file:
                            output.addfile(member, source_file)
                    else:
                        output.addfile(member)
                    matched.add(prefix)
        process.stdin.close()
        process.stdin = None
    finally:
        if process.stdin is not None:
            process.stdin.close()
        return_code = process.wait()
        if return_code:
            raise RuntimeError(
                f"restoring workspace data into {instance} failed "
                f"with exit code {return_code}"
            )
    missing = [prefix.rsplit("/", 1)[-1] for prefix in prefixes if prefix not in matched]
    if missing:
        raise RuntimeError(f"backup is missing workspace paths: {', '.join(missing)}")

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


def recover_instance(
    backup: Path,
    instance: str,
    *,
    user: str,
) -> int:
    backup = backup.expanduser().resolve()
    if not backup.is_file():
        raise FileNotFoundError(f"Backup not found: {backup}")
    if not instance_running(instance):
        incus("start", instance)
    wait_for_guest_tar(instance)
    restore_home_from_backup(backup, instance, user)
    print(f"Recovered {instance} from {backup}")
    return 0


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

    run_command = subparsers.add_parser(
        "run",
        help="Run a command using the guest login PATH",
    )
    run_command.add_argument("instance")
    run_command.add_argument("--user", default=None)
    run_command.add_argument(
        "--shell",
        metavar="COMMAND",
        help="Run COMMAND through the guest login shell",
    )
    run_command.add_argument("command_args", nargs="*")

    enter = subparsers.add_parser(
        "enter",
        help="Enter an instance as the current guest user, or root",
    )
    enter.add_argument("instance")
    enter.add_argument("user", nargs="?")

    image_build = subparsers.add_parser(
        "image-build",
        help="Build and import the nix-dev Incus image",
    )
    image_build.add_argument("--alias", default="nix-dev")
    image_build.add_argument("--out-link", type=Path, default=Path("results/nix-dev"))
    image_build.add_argument(
        "--replace",
        action="store_true",
        help="Replace an existing image alias",
    )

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
        elif args.command == "run":
            return run_in_instance(
                args.instance,
                args.command_args,
                shell=args.shell,
                username=args.user,
            )
        elif args.command == "enter":
            return enter_instance(args.instance, args.user)
        elif args.command == "image-build":
            return build_incus_image(
                args.alias,
                args.out_link,
                replace=args.replace,
            )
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
