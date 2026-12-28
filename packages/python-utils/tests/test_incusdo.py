import json
import hashlib
import os
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest import mock
from pathlib import Path


SOURCE_ROOT = Path(__file__).parents[1] / "src"
sys.path.insert(0, str(SOURCE_ROOT))

import incusdo


FAKE_INCUS = r"""#!/usr/bin/env python3
import json
import os
import sys
import tarfile
from pathlib import Path

root = Path(os.environ["FAKE_GUEST"])
log = Path(os.environ["FAKE_LOG"])
args = sys.argv[1:]
with log.open("a") as stream:
    stream.write(json.dumps(args) + "\n")

if args[:2] == ["list", "qit-test"]:
    print(json.dumps([{"name": "qit-test", "status": os.environ.get("FAKE_STATUS", "Stopped")}]))
elif args[0] in {"start", "stop"}:
    pass
elif args[0] == "exec":
    command = args[2:]
    if command and command[0] == "--":
        command = command[1:]
    if command[:3] == ["/run/current-system/sw/bin/id", "-u", "cdo"]:
        print("1000")
    elif "-xzf" in command:
        with tarfile.open(fileobj=sys.stdin.buffer, mode="r|gz") as archive:
            archive.extractall(root / "home" / "cdo")
else:
    raise SystemExit(f"unsupported fake incus command: {args}")
"""


class IncusdoIntegrationTests(unittest.TestCase):
    def make_backup(self, path: Path) -> None:
        with tarfile.open(path, "w") as archive:
            root = "backup/container/rootfs/home/cdo"
            for relative, content in {
                "src/agda-qit/Proof.agda": "module Proof where\n",
                ".local/share/opencode/session": "session",
                ".config/just-agda/custom.el": "(setq test t)\n",
            }.items():
                source = path.parent / relative.replace("/", "_")
                source.write_text(content)
                archive.add(source, arcname=f"{root}/{relative}")

    def test_recover_streams_workspace_without_importing_rootfs(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            guest = directory / "guest"
            (guest / "home/cdo").mkdir(parents=True)
            backup = directory / "qit-03.tar"
            self.make_backup(backup)

            fake = directory / "incus"
            fake.write_text(
                FAKE_INCUS.replace("#!/usr/bin/env python3", f"#!{sys.executable}")
            )
            fake.chmod(0o755)
            log = directory / "incus.log"
            environment = os.environ | {
                "PATH": f"{directory}:{os.environ['PATH']}",
                "FAKE_GUEST": str(guest),
                "FAKE_LOG": str(log),
                "FAKE_STATUS": "Stopped",
                "PYTHONPATH": str(SOURCE_ROOT),
            }

            result = subprocess.run(
                [
                    sys.executable,
                    "-c",
                    (
                        "import sys; "
                        "from pathlib import Path; "
                        "import incusdo; "
                        "raise SystemExit(incusdo.recover_instance("
                        "Path(sys.argv[1]), 'qit-test', user='cdo'))"
                    ),
                    str(backup),
                ],
                env=environment,
                check=True,
                capture_output=True,
                text=True,
            )

            self.assertIn("Recovered qit-test", result.stdout)
            self.assertEqual(
                (guest / "home/cdo/src/agda-qit/Proof.agda").read_text(),
                "module Proof where\n",
            )
            self.assertEqual(
                (guest / "home/cdo/.local/share/opencode/session").read_text(),
                "session",
            )
            self.assertEqual(
                (guest / "home/cdo/.config/just-agda/custom.el").read_text(),
                "(setq test t)\n",
            )
            commands = log.read_text()
            self.assertIn('"start", "qit-test"', commands)
            self.assertNotIn('"import"', commands)

            original_user_check = incusdo.guest_user_exists
            incusdo.guest_user_exists = lambda instance, username: True
            original_environment = os.environ.copy()
            os.environ.update(environment)
            try:
                incusdo.run_in_instance("qit-test", ["printf", "hello"], username="cdo")
                incusdo.run_in_instance(
                    "qit-test",
                    [],
                    shell="printf hello | tr a-z A-Z",
                    username="cdo",
                )
                incusdo.enter_instance("qit-test", "cdo")
            finally:
                incusdo.guest_user_exists = original_user_check
                os.environ.clear()
                os.environ.update(original_environment)
            commands = log.read_text()
            self.assertIn('"exec printf hello"', commands)
            self.assertIn("printf hello | tr a-z A-Z", commands)
            self.assertIn('"/run/current-system/sw/bin/su", "-", "cdo"', commands)

    def test_build_incus_image_refuses_existing_alias(self):
        with tempfile.TemporaryDirectory() as directory:
            with mock.patch.object(incusdo, "incus", return_value=mock.Mock()):
                with self.assertRaisesRegex(RuntimeError, "existing Incus image alias"):
                    incusdo.build_incus_image(
                        "nix-dev",
                        Path(directory) / "image",
                        replace=False,
                    )

    def test_build_incus_image_imports_archives_and_reports_info(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "image"
            output.mkdir()
            (output / "metadata.tar.xz").write_bytes(b"metadata")
            (output / "rootfs.tar.xz").write_bytes(b"rootfs")
            info = mock.Mock(stdout="Fingerprint: test\n")

            with (
                mock.patch.object(
                    incusdo,
                    "incus",
                    side_effect=[RuntimeError("missing"), None, info],
                ) as incus,
                mock.patch.object(incusdo, "run") as run,
                mock.patch("builtins.print") as print_,
            ):
                incusdo.build_incus_image(
                    "nix-dev-test",
                    output,
                    replace=True,
                )

            run.assert_called_once_with(
                [
                    "nix",
                    "build",
                    ".#nix-dev",
                    "--out-link",
                    str(output),
                    "--no-write-lock-file",
                ]
            )
            self.assertEqual(
                incus.call_args_list[1].args,
                (
                    "image",
                    "import",
                    str(output / "metadata.tar.xz"),
                    str(output / "rootfs.tar.xz"),
                    "--alias",
                    "nix-dev-test",
                ),
            )
            print_.assert_called_once_with("Fingerprint: test\n", end="")

    def test_build_incus_image_reuses_existing_fingerprint(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "image"
            output.mkdir()
            metadata = output / "metadata.tar.xz"
            rootfs = output / "rootfs.tar.xz"
            metadata.write_bytes(b"metadata")
            rootfs.write_bytes(b"rootfs")
            info = mock.Mock(stdout="Fingerprint: test\n")

            with (
                mock.patch.object(
                    incusdo,
                    "incus",
                    side_effect=[
                        RuntimeError("missing"),
                        RuntimeError("Image with same fingerprint already exists"),
                        None,
                        info,
                    ],
                ) as incus,
                mock.patch.object(incusdo, "run"),
                mock.patch("builtins.print"),
            ):
                incusdo.build_incus_image("nix-dev-test", output, replace=False)

            digest = hashlib.sha256(b"metadata" + b"rootfs").hexdigest()
            self.assertEqual(
                incus.call_args_list[2].args,
                ("image", "alias", "create", "nix-dev-test", digest),
            )

    def test_build_incus_image_preserves_output_symlink(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            target = directory / "previous-result"
            target.mkdir()
            output = directory / "results"
            output.symlink_to(target, target_is_directory=True)

            with (
                mock.patch.object(
                    incusdo,
                    "incus",
                    side_effect=[RuntimeError("missing"), None, mock.Mock(stdout="")],
                ),
                mock.patch.object(incusdo, "run") as run,
            ):
                with self.assertRaises(FileNotFoundError):
                    incusdo.build_incus_image("nix-dev", output, replace=False)

            self.assertEqual(
                run.call_args.args[0][run.call_args.args[0].index("--out-link") + 1],
                str(output),
            )


if __name__ == "__main__":
    unittest.main()
