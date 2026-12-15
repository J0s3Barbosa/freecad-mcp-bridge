"""Shared environment loading and XML-RPC client helpers for smoke tests."""

from __future__ import annotations

import base64
import http.client
import os
from pathlib import Path
import xmlrpc.client


def load_env(path: str | Path, *, override: bool = False) -> dict[str, str]:
    """Load key=value pairs from a dotenv file into os.environ.

    Follows 12-factor precedence by default (existing non-empty process
    environment variables are preserved unless override=True).
    """
    env_path = Path(path)
    loaded: dict[str, str] = {}
    if not env_path.is_file():
        return loaded

    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue

        if line.startswith("export ") or line.startswith("export\t"):
            line = line[6:].strip()

        if "=" not in line:
            continue

        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if not key:
            continue

        if len(value) >= 2 and (
            (value[0] == '"' and value[-1] == '"')
            or (value[0] == "'" and value[-1] == "'")
        ):
            value = value[1:-1]

        loaded[key] = value
        existing = os.environ.get(key)
        if override or not existing:
            os.environ[key] = value

    return loaded


class _AuthTimeoutTransport(xmlrpc.client.Transport):
    """XML-RPC HTTP transport with explicit socket timeout and optional auth."""

    def __init__(self, timeout: float = 15.0, token: str | None = None) -> None:
        super().__init__()
        self.timeout = timeout
        self._extra_headers: list[tuple[str, str]] = []
        if token:
            if token.isascii():
                self._extra_headers.append(("Authorization", f"Bearer {token}"))
            else:
                encoded = base64.b64encode(f":{token}".encode("utf-8")).decode("ascii")
                self._extra_headers.append(("Authorization", f"Basic {encoded}"))

    def make_connection(
        self, host: str | tuple[str, dict[str, str]]
    ) -> http.client.HTTPConnection:
        conn = super().make_connection(host)
        conn.timeout = self.timeout
        return conn

    def send_headers(
        self,
        connection: http.client.HTTPConnection,
        headers: list[tuple[str, str]],
    ) -> None:
        super().send_headers(connection, headers)
        for key, value in self._extra_headers:
            connection.putheader(key, value)


def create_rpc_proxy(
    host: str,
    port: int,
    *,
    token: str | None = None,
    timeout: float = 15.0,
) -> xmlrpc.client.ServerProxy:
    """Create a timeout-bounded XML-RPC ServerProxy for the FreeCAD addon."""
    uri = f"http://{host}:{port}"
    transport = _AuthTimeoutTransport(timeout=timeout, token=token)
    return xmlrpc.client.ServerProxy(uri, allow_none=True, transport=transport)
