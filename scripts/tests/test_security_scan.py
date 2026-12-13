import base64
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from scripts.security_scan import scan_path, scan_text


class SecretScanTests(unittest.TestCase):
    def test_detects_private_key_header(self):
        self.assertIn((1, "private-key"), scan_text("-----BEGIN " + "PRIVATE KEY-----"))

    def test_detects_github_token_without_echoing_value(self):
        result = scan_text("TOKEN=ghp_" + "A" * 40)
        self.assertIn((1, "github-token"), result)

    def test_detects_sensitive_assignment(self):
        result = scan_text("STRIPE_SECRET_KEY=" + "sk_live_" + "12345678901234567890")
        self.assertTrue(any(label == "sensitive-assignment" for _, label in result))

    def test_ignores_documented_placeholder(self):
        self.assertEqual([], scan_text("SUPABASE_SERVICE_ROLE_KEY=" + "your_secret_here"))

    def test_detects_legacy_service_role_jwt(self):
        header = base64.urlsafe_b64encode(b'{"alg":"HS256"}').decode().rstrip("=")
        payload = base64.urlsafe_b64encode(json.dumps({"role": "service_role"}).encode()).decode().rstrip("=")
        token = f"{header}.{payload}.signaturevalue123456"
        result = scan_text("SUPABASE_SERVICE_ROLE_KEY=" + token)
        self.assertTrue(any(label.startswith("supabase-service-role") for _, label in result))

    def test_scans_files_but_skips_binary_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "bad.env").write_text("PAYMENT_SECRET_KEY=" + "not-a-placeholder-secret", encoding="utf-8")
            (root / "image.png").write_bytes(b"\x00ghp_" + b"A" * 40)
            findings = scan_path(root)
            self.assertEqual(1, len(findings))
            self.assertEqual(Path("bad.env"), findings[0][0])


if __name__ == "__main__":
    unittest.main()
