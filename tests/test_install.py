import os, pathlib, subprocess, tempfile, unittest

SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "install.sh"


class InstallTest(unittest.TestCase):
    def run_check(self, gentoo=True, profile="default/linux/amd64/23.0", args=()):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "etc/portage").mkdir(parents=True)
            (root / "var/lib/portage").mkdir(parents=True)
            (root / "var/lib/portage/world").touch()
            (root / "etc/portage/make.profile").symlink_to(root / profile)
            (root / "bin").mkdir()
            (root / "bin/doas").write_text("#!/bin/sh\nexit 1\n")
            (root / "bin/doas").chmod(0o755)
            if gentoo:
                (root / "etc/gentoo-release").touch()
            env = dict(os.environ, BINHOST_ROOT=d, HOME=d,
                       PATH=f"{d}/bin:{os.environ['PATH']}")
            return subprocess.run(["bash", str(SCRIPT), "--check", *args],
                                  env=env, capture_output=True, text=True)

    def test_check_passes(self):
        r = self.run_check()
        if os.geteuid() == 0:
            self.assertIn("normal user", r.stderr)
        else:
            self.assertIn("Check passed", r.stdout, r.stderr)

    def test_refusals(self):
        for kw in ({"gentoo": False}, {"profile": "default/linux/amd64/23.0/musl"},
                   {"args": ("bad name",)}, {"args": ("--nope",)}):
            self.assertNotEqual(self.run_check(**kw).returncode, 0, kw)


if __name__ == "__main__":
    unittest.main()
