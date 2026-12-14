import base64
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from security_scan import scan_git_history, scan_path, scan_text


class SecretScanTests(unittest.TestCase):
    def test_detects_private_key_header(self):
        self.assertIn((1, "private-key"), scan_text("-----BEGIN " + "PRIVATE KEY-----"))

    def test_detects_github_token_without_echoing_value(self):
        self.assertIn((1, "github-token"), scan_text("TOKEN=ghp_" + "A" * 40))

    def test_detects_sensitive_assignment(self):
        result = scan_text("STRIPE_SECRET_KEY=" + "sk_live_" + "12345678901234567890")
        self.assertTrue(any(label == "sensitive-assignment" for _, label in result))

    def test_ignores_documented_placeholder(self):
        self.assertEqual([], scan_text("SUPABASE_SERVICE_ROLE_KEY=" + "your_secret_here"))

    def test_ignores_environment_variable_reference(self):
        self.assertEqual([], scan_text("SUPABASE_ACCESS_TOKEN=$" + "{SUPABASE_TOKEN}"))

    def test_detects_legacy_service_role_jwt(self):
        header = base64.urlsafe_b64encode(b'{"alg":"HS256"}').decode().rstrip("=")
        payload = base64.urlsafe_b64encode(json.dumps({"role": "service_role"}).encode()).decode().rstrip("=")
        token = f"{header}.{payload}.signaturevalue123456"
        result = scan_text("SUPABASE_SERVICE_ROLE_KEY=" + token)
        self.assertTrue(any(label.startswith("supabase-service-role") for _, label in result))

    def test_detects_additional_provider_tokens(self):
        sample = "\n".join([
            "GITLAB_TOKEN=glpat-" + "A" * 30,
            "AWS_ACCESS_KEY_ID=AKIA" + "A" * 16,
            "SLACK_TOKEN=xoxb-" + "1234567890-abcdef",
            "NPM_TOKEN=npm_" + "A" * 36,
            "PYPI_TOKEN=pypi-" + "A" * 40,
            "GOOGLE_API_KEY=AIza" + "A" * 35,
            "STRIPE_WEBHOOK_SECRET=whsec_" + "A" * 32,
        ])
        labels = {label for _, label in scan_text(sample)}
        self.assertTrue({
            "gitlab-token", "aws-access-key", "slack-token", "npm-token",
            "pypi-token", "google-api-key", "stripe-webhook-secret",
        }.issubset(labels))

    def test_scans_files_but_skips_binary_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "bad.env").write_text("PAYMENT_SECRET_KEY=" + "not-a-placeholder-secret", encoding="utf-8")
            (root / "image.png").write_bytes(b"\x00ghp_" + b"A" * 40)
            findings = scan_path(root)
            self.assertEqual(1, len(findings))
            self.assertEqual(Path("bad.env"), findings[0][0])

    def test_scanner_does_not_echo_secret_value_in_findings(self):
        value = "ghp_" + "B" * 40
        rendered = "\n".join(f"{line}:{label}" for line, label in scan_text("TOKEN=" + value))
        self.assertNotIn(value, rendered)
        self.assertIn("github-token", rendered)

    def test_scans_removed_secret_from_reachable_git_history(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            subprocess.run(["git", "init", str(root)], check=True, capture_output=True)
            subprocess.run(["git", "-C", str(root), "config", "user.email", "test@example.invalid"], check=True)
            subprocess.run(["git", "-C", str(root), "config", "user.name", "Scanner Test"], check=True)
            nested = root / "nested" / "folder"
            nested.mkdir(parents=True)
            secret_file = nested / "history.txt"
            secret_file.write_text("TOKEN=ghp_" + "C" * 40, encoding="utf-8")
            subprocess.run(["git", "-C", str(root), "add", "nested"], check=True)
            subprocess.run(["git", "-C", str(root), "commit", "-m", "add nested test secret"], check=True, capture_output=True)
            secret_file.write_text("cleaned\n", encoding="utf-8")
            subprocess.run(["git", "-C", str(root), "add", "nested"], check=True)
            subprocess.run(["git", "-C", str(root), "commit", "-m", "remove nested test secret"], check=True, capture_output=True)
            findings = scan_git_history(root)
            self.assertTrue(any(path == "git-history:nested/folder/history.txt" and label == "github-token" for path, _, label in findings))


if __name__ == "__main__":
    unittest.main()