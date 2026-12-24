import argparse
import subprocess
import os
import sys
import yaml
from pathlib import Path


def eprint(*args, **kwargs):
    return print(*args, **kwargs, file=sys.stderr)


def run_system_backup():
    service = "restic-backups-borgbase.service"
    journal = subprocess.Popen(
        [
            "sudo",
            "journalctl",
            "--follow",
            "--unit",
            service,
            "--lines",
            "0",
            "--no-pager",
            "--output",
            "cat",
        ]
    )
    try:
        proc = subprocess.run(["sudo", "systemctl", "start", "--wait", service])
        return proc.returncode
    finally:
        journal.terminate()
        journal.wait()


def get_machine_secrets(file):
    try:
        result = subprocess.run(
            ["sops", "--decrypt", file],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            encoding="utf-8",
        )
        secrets = yaml.safe_load(result.stdout)
    except subprocess.CalledProcessError as e:
        eprint(f"Error decrypting secrets: {e.stderr}")
        sys.exit(1)

    try:
        entry = secrets["restic"]
        url = entry["url"]
        password = entry["key"]
        return url, password
    except KeyError:
        print(f"Could not find restic.url or restic.password in secret file.")
        sys.exit(1)


def main():
    if (
        sys.argv[1:] == ["backup-system"]
        or len(sys.argv) == 4
        and sys.argv[1] == "backup-system"
        and sys.argv[2] in ("-m", "--machine")
    ):
        sys.exit(run_system_backup())

    parser = argparse.ArgumentParser(
        description="Restic wrapper with SOPS-managed secrets"
    )
    parser.add_argument(
        "--machine", "-m", required=True, help="Machine name to look up in secrets"
    )
    parser.add_argument(
        "restic_args", nargs=argparse.REMAINDER, help="Arguments to pass to restic"
    )
    args = parser.parse_args()

    restic_args = args.restic_args
    if restic_args and restic_args[0] == "--":
        restic_args = restic_args[1:]

    default_secrets_path = (
        f"{os.environ["HOME"]}/.local/secure/mutix/hosts/{args.machine}.yaml"
    )
    secrets_path = Path(os.environ.get("MUTIX_SECRETS_PATH", default_secrets_path))
    url, password = get_machine_secrets(secrets_path)

    env = os.environ.copy()
    env["RESTIC_REPOSITORY"] = url
    env["RESTIC_PASSWORD"] = password

    try:
        proc = subprocess.run(["restic"] + restic_args, env=env)
        sys.exit(proc.returncode)
    except FileNotFoundError:
        print("restic not found in PATH.")
        sys.exit(127)


if __name__ == "__main__":
    main()
