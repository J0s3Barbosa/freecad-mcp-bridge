"""End-to-end smoke test creating a parametric cylinder in FreeCAD via XML-RPC."""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import sys

_TESTS_DIR = Path(__file__).resolve().parent
if str(_TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

from env_loader import create_rpc_proxy, load_env  # noqa: E402


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Create a test cylinder in FreeCAD via the XML-RPC addon."
    )
    parser.add_argument(
        "--doc-name",
        default="MCPTest",
        help="Target FreeCAD document name if no active document exists (default: MCPTest).",
    )
    parser.add_argument(
        "--object-name",
        default="MCP_Cylinder",
        help="Name for the created cylinder object (default: MCP_Cylinder).",
    )
    parser.add_argument(
        "--radius",
        type=float,
        default=10.0,
        help="Cylinder radius in mm (default: 10.0).",
    )
    parser.add_argument(
        "--height",
        type=float,
        default=20.0,
        help="Cylinder height in mm (default: 20.0).",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=30.0,
        help="Socket timeout in seconds (default: 30.0).",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    repo_root = _TESTS_DIR.parent
    load_env(repo_root / ".env")

    if os.environ.get("FREECAD_MCP_RESTRICTED", "").lower() == "true":
        print(
            "FREECAD_MCP_RESTRICTED=true: arbitrary Python execution (execute_code) "
            "is intentionally disabled in restricted mode."
        )
        return 1

    host = os.environ.get("FREECAD_RPC_HOST") or "localhost"
    port = int(os.environ.get("FREECAD_RPC_PORT") or "9875")
    token = os.environ.get("FREECAD_MCP_TOKEN") or None

    uri = f"http://{host}:{port}"
    proxy = create_rpc_proxy(host, port, token=token, timeout=args.timeout)

    try:
        if not proxy.ping():
            print("RPC ping failed")
            return 1
    except OSError as exc:
        print(f"RPC unreachable at {uri}: {exc}")
        print("Start FreeCAD -> Workbench: MCP Addon -> Start RPC Server")
        return 1

    code = f"""
import FreeCAD
import Part

doc = FreeCAD.ActiveDocument
if doc is None:
    doc = FreeCAD.newDocument({args.doc_name!r})

cyl = doc.addObject("Part::Cylinder", {args.object_name!r})
cyl.Radius = {args.radius}
cyl.Height = {args.height}
doc.recompute()
"""
    result = proxy.execute_code(code)
    print(result)
    return 0 if isinstance(result, dict) and result.get("success") else 1


if __name__ == "__main__":
    raise SystemExit(main())
