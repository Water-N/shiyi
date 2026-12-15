import json
from pathlib import Path
import tempfile
import unittest
import uuid
from unittest.mock import patch

import configure
from sessions import SessionIssuer, UsageLedger


class ManagedAccessTests(unittest.TestCase):
    def test_signed_session_expires_and_rejects_tampering(self):
        issuer = SessionIssuer("operator-secret-for-unit-tests")
        identity = str(uuid.uuid4())
        token, expiry = issuer.issue(identity, now=1000)
        principal = issuer.resolve(token, now=1001)
        self.assertIsNotNone(principal)
        self.assertNotIn(identity, principal)
        self.assertIsNone(issuer.resolve(token, now=expiry))
        self.assertIsNone(issuer.resolve(token[:-1] + ("0" if token[-1] != "0" else "1"), now=1001))
        self.assertIsNone(SessionIssuer("different-server-secret").resolve(token, now=1001))
        self.assertIsNone(issuer.resolve("malformed"))

    def test_new_session_does_not_reset_installation_identity(self):
        issuer = SessionIssuer("operator-secret-for-unit-tests")
        identity = str(uuid.uuid4())
        first, _ = issuer.issue(identity, now=1000)
        second, _ = issuer.issue(identity, now=1005)
        self.assertEqual(issuer.resolve(first, now=1006), issuer.resolve(second, now=1006))

    def test_usage_caps_survive_restart_and_reset_on_next_utc_day(self):
        with tempfile.TemporaryDirectory(prefix="shiyi-usage-") as temporary:
            path = str(Path(temporary) / "usage.sqlite3")
            first = UsageLedger(path, per_device=1, total=2)
            self.assertIsNone(first.reserve("a", now=1700000000))
            first.close()
            restored = UsageLedger(path, per_device=1, total=2)
            try:
                self.assertEqual(restored.reserve("a", now=1700000001), "device")
                self.assertIsNone(restored.reserve("b", now=1700000001))
                self.assertEqual(restored.reserve("c", now=1700000001), "global")
                self.assertIsNone(restored.reserve("a", now=1700086400))
            finally:
                restored.close()

    def test_preview_defaults_to_this_computer(self):
        self.assertEqual(configure.local_service_address(), "http://127.0.0.1:8765")
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            with patch.multiple(configure, ROOT=directory, ENV_PATH=directory / ".env",
                                DEPLOYMENT_PATH=directory / "deployment.json"):
                configure.save_settings("https://api.example.com/v1", "test-model",
                                        "dummy-test-provider-key", configure.local_service_address(), 2, 8)
                self.assertEqual(configure.read_settings()["SHIYI_HOST"], "127.0.0.1")

    def test_owner_key_stays_out_of_client_deployment_config(self):
        with tempfile.TemporaryDirectory(prefix="shiyi-config-") as temporary:
            directory = Path(temporary)
            with patch.multiple(configure, ROOT=directory, ENV_PATH=directory / ".env", DEPLOYMENT_PATH=directory / "deployment.json"):
                configure.save_settings("https://api.example.com/v1", "test-model", "dummy-test-provider-key", "http://192.168.1.20:8765", 20, 100)
                self.assertEqual(json.loads((directory / "deployment.json").read_text()), {"service_url": "http://192.168.1.20:8765"})
                self.assertNotIn("dummy-test-provider-key", (directory / "deployment.json").read_text())
                saved = configure.read_settings()
                self.assertEqual(saved["AI_CHAT_COMPLETIONS_URL"], "https://api.example.com/v1/chat/completions")
                self.assertEqual(saved["AI_API_KEY"], "dummy-test-provider-key")
                configure.save_settings(saved["AI_CHAT_COMPLETIONS_URL"], "updated-model", "", "https://assistant.example.com/shiyi-assistant", 20, 100)
                self.assertEqual(configure.read_settings()["AI_API_KEY"], "dummy-test-provider-key")
                self.assertEqual(json.loads((directory / "deployment.json").read_text())["service_url"], "https://assistant.example.com/shiyi-assistant")

    def test_owner_config_rejects_public_http_and_credentials_in_url(self):
        for value in ("http://public.example.com/v1", "https://name:password@example.com/v1", "https://example.com?key=secret"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                configure.normalize_upstream(value)
