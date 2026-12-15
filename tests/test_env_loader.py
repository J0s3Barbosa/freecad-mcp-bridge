"""Unit tests for tests.env_loader (no live FreeCAD instance required)."""

from __future__ import annotations

import base64
import os
from pathlib import Path
import sys
import tempfile
import unittest

_TESTS_DIR = Path(__file__).resolve().parent
if str(_TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

from env_loader import _AuthTimeoutTransport, create_rpc_proxy, load_env  # noqa: E402


class LoadEnvTests(unittest.TestCase):
    def setUp(self) -> None:
        self._saved_env = os.environ.copy()

    def tearDown(self) -> None:
        os.environ.clear()
        os.environ.update(self._saved_env)

    def test_parses_valid_entries_and_ignores_comments_and_malformed_lines(self) -> None:
        content = "\n".join(
            [
                "# Leading comment",
                "",
                "MALFORMED_LINE_WITHOUT_EQUALS",
                "=MISSING_KEY",
                "PLAIN_KEY=plain_value",
                'DOUBLE_QUOTED="value with spaces and # hash"',
                "SINGLE_QUOTED='single quoted = value'",
                "export EXPORTED_KEY=exported_val",
                "VALUE_WITH_EQUALS=a=b=c",
            ]
        )
        with tempfile.TemporaryDirectory() as tmp:
            env_file = Path(tmp) / ".env"
            env_file.write_text(content, encoding="utf-8")
            os.environ.pop("PLAIN_KEY", None)
            os.environ.pop("DOUBLE_QUOTED", None)
            os.environ.pop("SINGLE_QUOTED", None)
            os.environ.pop("EXPORTED_KEY", None)
            os.environ.pop("VALUE_WITH_EQUALS", None)

            parsed = load_env(env_file)

        self.assertEqual(parsed["PLAIN_KEY"], "plain_value")
        self.assertEqual(parsed["DOUBLE_QUOTED"], "value with spaces and # hash")
        self.assertEqual(parsed["SINGLE_QUOTED"], "single quoted = value")
        self.assertEqual(parsed["EXPORTED_KEY"], "exported_val")
        self.assertEqual(parsed["VALUE_WITH_EQUALS"], "a=b=c")
        self.assertEqual(os.environ["DOUBLE_QUOTED"], "value with spaces and # hash")

    def test_respects_existing_env_unless_override_true(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            env_file = Path(tmp) / ".env"
            env_file.write_text("SAMPLE_VAR=from_file\n", encoding="utf-8")

            os.environ["SAMPLE_VAR"] = "from_process"
            load_env(env_file, override=False)
            self.assertEqual(os.environ["SAMPLE_VAR"], "from_process")

            load_env(env_file, override=True)
            self.assertEqual(os.environ["SAMPLE_VAR"], "from_file")

    def test_missing_file_returns_empty_dict(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = load_env(Path(tmp) / "does_not_exist.env")
        self.assertEqual(result, {})


class RpcProxyTests(unittest.TestCase):
    def test_transport_configures_bearer_token_and_timeout(self) -> None:
        transport = _AuthTimeoutTransport(timeout=7.5, token="secret-token")
        self.assertEqual(transport.timeout, 7.5)
        self.assertEqual(
            transport._extra_headers,
            [("Authorization", "Bearer secret-token")],
        )

    def test_transport_uses_basic_auth_for_non_ascii_token(self) -> None:
        token = "t\u00f6ken"
        transport = _AuthTimeoutTransport(timeout=5.0, token=token)
        expected = base64.b64encode(f":{token}".encode("utf-8")).decode("ascii")
        self.assertEqual(
            transport._extra_headers,
            [("Authorization", f"Basic {expected}")],
        )

    def test_create_rpc_proxy_builds_proxy_without_network(self) -> None:
        proxy = create_rpc_proxy("localhost", 9875, token="abc", timeout=12.0)
        self.assertIsNotNone(proxy)


if __name__ == "__main__":
    unittest.main()
