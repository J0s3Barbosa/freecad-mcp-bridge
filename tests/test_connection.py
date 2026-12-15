"""Smoke test verifying FreeCAD XML-RPC connectivity and MCP stdio tool listing."""

from __future__ import annotations

import argparse
import asyncio
import os
from pathlib import Path
import sys

_TESTS_DIR = Path(__file__).resolve().parent
if str(_TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

from env_loader import create_rpc_proxy, load_env  # noqa: E402


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Verify FreeCAD Addon XML-RPC ping and MCP stdio bridge tool listing."
    )
    parser.add_argument(
        "--rpc-only",
        action="store_true",
        help="Only verify XML-RPC ping; skip launching the MCP stdio bridge.",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=15.0,
        help="Socket timeout in seconds for the XML-RPC ping (default: 15.0).",
    )
    return parser.parse_args(argv)


def test_rpc(host: str, port: int, token: str | None, timeout: float) -> bool:
    uri = f"http://{host}:{port}"
    proxy = create_rpc_proxy(host, port, token=token, timeout=timeout)
    try:
        ok = proxy.ping()
        print(f"RPC ping {uri}: {ok}")
        return bool(ok)
    except ConnectionRefusedError:
        print(f"RPC unreachable at {uri}")
        print("Open FreeCAD -> Workbench: MCP Addon -> Start RPC Server.")
        return False
    except OSError as exc:
        print(f"RPC error at {uri}: {exc}")
        return False


async def test_mcp(repo_root: Path) -> bool:
    try:
        from mcp.client.session import ClientSession
        from mcp.client.stdio import StdioServerParameters, stdio_client
    except ImportError:
        print("Python package 'mcp' is not installed in this interpreter.")
        print("Run with uv: uv run --with mcp python tests/test_connection.py")
        return False

    runner = repo_root / "run-mcp-stdio.ps1"
    params = StdioServerParameters(
        command="powershell",
        args=[
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            str(runner),
        ],
    )
    async with stdio_client(params) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()
            tools = await session.list_tools()
            names = sorted(tool.name for tool in tools.tools)
            print(f"MCP tools={len(names)}: {', '.join(names)}")
            return len(names) > 0


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    repo_root = _TESTS_DIR.parent
    load_env(repo_root / ".env")

    host = os.environ.get("FREECAD_RPC_HOST") or "localhost"
    port = int(os.environ.get("FREECAD_RPC_PORT") or "9875")
    token = os.environ.get("FREECAD_MCP_TOKEN") or None

    if not test_rpc(host, port, token, args.timeout):
        return 1

    if args.rpc_only:
        return 0

    mcp_ok = asyncio.run(test_mcp(repo_root))
    return 0 if mcp_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
