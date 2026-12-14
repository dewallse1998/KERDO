import tempfile
import unittest
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from verify_flutter_project import inspect_project


class FlutterProjectPreflightTests(unittest.TestCase):
    def make_valid_project(self, root: Path) -> None:
        for relative in (
            "lib",
            "test",
            "android/app/src/main",
            "supabase/migrations",
        ):
            (root / relative).mkdir(parents=True, exist_ok=True)
        (root / "pubspec.yaml").write_text("name: kerdo\n", encoding="utf-8")
        (root / "lib/main.dart").write_text("void main() {}\n", encoding="utf-8")
        (root / "test/smoke_test.dart").write_text("void main() {}\n", encoding="utf-8")
        (root / "android/app/src/main/AndroidManifest.xml").write_text("<manifest />\n", encoding="utf-8")
        (root / "supabase/migrations/0001_init.sql").write_text("select 1;\n", encoding="utf-8")

    def test_valid_flutter_android_supabase_layout(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_valid_project(root)
            self.assertEqual([], inspect_project(root))

    def test_reports_missing_android_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_valid_project(root)
            (root / "android/app/src/main/AndroidManifest.xml").unlink()
            problems = inspect_project(root)
            self.assertTrue(any("AndroidManifest.xml" in problem for problem in problems))

    def test_reports_missing_flutter_tests(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_valid_project(root)
            (root / "test/smoke_test.dart").unlink()
            problems = inspect_project(root)
            self.assertTrue(any("no Dart test file" in problem for problem in problems))

    def test_reports_missing_supabase_migrations(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_valid_project(root)
            (root / "supabase/migrations/0001_init.sql").unlink()
            problems = inspect_project(root)
            self.assertTrue(any("no SQL migration" in problem for problem in problems))

    def test_reports_empty_pubspec_and_missing_main(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_valid_project(root)
            (root / "pubspec.yaml").write_text("", encoding="utf-8")
            (root / "lib/main.dart").unlink()
            problems = inspect_project(root)
            self.assertTrue(any("empty: pubspec.yaml" in problem for problem in problems))
            self.assertTrue(any("missing required file: lib/main.dart" in problem for problem in problems))


if __name__ == "__main__":
    unittest.main()
