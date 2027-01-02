import json, os, pathlib, sys, tempfile, unittest
from unittest import mock

os.environ.setdefault("GITHUB_REPOSITORY", "me/repo")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "ci"))
import release

URL = "URI: https://github.com/me/repo/releases/download/"


class ReleaseTest(unittest.TestCase):
    def test_release_tag_reads_header_only(self):
        self.assertEqual(release.release_tag(URL + "binhost-3\n\nCPV: a/b"), "binhost-3")
        self.assertIsNone(release.release_tag("VERSION: 0\n\n" + URL + "x"))

    def cleanup(self, current, previous, delete=""):
        rels = [{"tagName": f"binhost-{n}", "isDraft": False,
                 "publishedAt": f"2020-01-0{n}T00:00:00Z"} for n in (1, 2, 3)]
        rels.append({"tagName": "v1.0", "isDraft": False,
                     "publishedAt": "2020-01-01T00:00:00Z"})
        gone = []

        def gh(*a, **k):
            if a[1] == "list":
                return json.dumps(rels)
            gone.append(a[2])
            return ""

        old = os.getcwd()
        with tempfile.TemporaryDirectory() as d:
            os.chdir(d)
            try:
                os.mkdir("site")
                pathlib.Path("site/Packages").write_text(URL + current + "\n\n")
                pathlib.Path(".previous-release").write_text(previous)
                with mock.patch.object(release, "gh", gh), \
                        mock.patch.dict(os.environ, {"DELETE": delete}):
                    release.cleanup()
            finally:
                os.chdir(old)
        return sorted(gone)

    def test_keeps_current_previous_and_foreign_releases(self):
        self.assertEqual(self.cleanup("binhost-3", "binhost-2"), ["binhost-1"])

    def test_delete_keeps_only_current(self):
        self.assertEqual(self.cleanup("binhost-3", "binhost-2", "all"),
                         ["binhost-1", "binhost-2"])

    def test_unreadable_live_index_keeps_newest_two(self):
        self.assertEqual(self.cleanup("binhost-3", ""), ["binhost-1"])


if __name__ == "__main__":
    unittest.main()
