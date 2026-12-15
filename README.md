# freecad-mcp-bridge

Clean, environment-driven Windows setup, `stdio` MCP bridge wrapper, and smoke tests for **FreeCAD 1.1+** powered by [neka-nat/freecad-mcp](https://github.com/neka-nat/freecad-mcp).

---

## Architecture

```text
LM Studio / Cursor / VS Code / Claude
        │
        ▼  MCP over stdio (stdout = JSON-RPC only, stderr = diagnostics)
  run-mcp-stdio.ps1
        │
        ▼  uvx freecad-mcp==0.1.34
  freecad-mcp server
        │
        ▼  XML-RPC (http://localhost:9875)
  FreeCAD 1.1+ GUI + FreeCADMCP Addon
```

### Design Highlights

- **Zero hardcoded machine paths:** All executable paths, addon directories, RPC hosts, and upstream versions live in `.env` (gitignored), starting from `.env.example`.
- **Supply-chain pinned by default:** `FREECAD_MCP_UPSTREAM_REF` (`v0.1.34`) and `FREECAD_MCP_PACKAGE_SPEC` (`freecad-mcp==0.1.34`) are explicitly pinned rather than floating on `main`/`latest`.
- **`stdio`-safe PowerShell wrapper:** `run-mcp-stdio.ps1` never writes diagnostics to `stdout` (preventing JSON-RPC corruption) and respects MCP client environment overrides.
- **Security controls built in:** Supports `--restricted` (`FREECAD_MCP_RESTRICTED=true`), Bearer token authentication via `FREECAD_MCP_TOKEN` (never CLI args), and warns on non-loopback hosts without auth. See [SECURITY.md](SECURITY.md).
- **PowerShell 5.1 & 7+ compatible:** Written without PowerShell 7-only syntax.

---

## Prerequisites

| Requirement | Notes |
|---|---|
| **Windows 10/11** | Windows PowerShell 5.1+ (built-in) or PowerShell 7+ |
| **FreeCAD 1.1+** | Installed locally; path configured via `FREECAD_EXE` in `.env` |
| **uv / uvx** | [Install uv](https://docs.astral.sh/uv/) (`uv` also manages the Python 3.12+ runtime required by `freecad-mcp`) |
| **git** | Required by `setup.ps1` to fetch the pinned FreeCAD addon |
| **Tool-capable LLM** | Required if using local models in LM Studio (e.g., Qwen2.5, Llama 3.1+, Mistral tool variants) |

---

## Quick Start

### 1. Clone and configure `.env`

```powershell
git clone https://github.com/J0s3Barbosa/freecad-mcp-bridge.git
cd freecad-mcp-bridge
Copy-Item .env.example .env
```

Edit `.env` and set `FREECAD_EXE` to your local `FreeCAD.exe` path (for example `C:/Program Files/FreeCAD 1.1/bin/FreeCAD.exe`).

### 2. Run one-time setup

```powershell
.\setup.ps1
```

`setup.ps1` will:
1. Validate `FREECAD_EXE`, `FREECAD_MOD_DIR`, and `git`
2. Shallow-fetch `neka-nat/freecad-mcp` at `FREECAD_MCP_UPSTREAM_REF` into `upstream/` (gitignored)
3. Install `addon\FreeCADMCP` into `%APPDATA%\FreeCAD\v1-1\Mod\FreeCADMCP`
4. Resolve `uvx`, persist `UVX_EXE` into your local `.env` (helpful for GUI MCP clients that spawn with a minimal `PATH`), and prefetch `FREECAD_MCP_PACKAGE_SPEC`
5. Generate a local `mcp-client-config.generated.json` (gitignored) ready to paste into your MCP client

> Optional flags: `.\setup.ps1 -SkipPrefetch` (skip `uvx` prefetch) or `.\setup.ps1 -Force` (refresh `UVX_EXE` in `.env`).

### 3. Launch FreeCAD and start the RPC server

```powershell
.\launch-freecad.ps1
```

Inside FreeCAD:
1. Switch Workbench to **MCP Addon**
2. Click **Start RPC Server** (default port `9875`)
3. Optional: enable **Auto-Start Server** for future sessions

---

## Configuration Reference (`.env`)

All variables below are defined in [`.env.example`](.env.example). Variables already provided by your MCP client's `env` block take precedence over `.env`. Windows environment variables such as `%APPDATA%` and `%USERPROFILE%` are expanded automatically for path fields.

| Variable | Default | Purpose |
|---|---|---|
| `FREECAD_EXE` | `C:/Program Files/FreeCAD 1.1/bin/FreeCAD.exe` | Full path to `FreeCAD.exe` launched by `launch-freecad.ps1` |
| `FREECAD_CMD` | *(empty)* | Optional path to `FreeCADCmd.exe` passed to upstream `--freecadcmd` |
| `FREECAD_MOD_DIR` | `%APPDATA%/FreeCAD/v1-1/Mod` | Target FreeCAD `Mod` folder for `FreeCADMCP` addon installation |
| `FREECAD_RPC_HOST` | `localhost` | FreeCAD addon XML-RPC host (`--host`) |
| `FREECAD_RPC_PORT` | `9875` | XML-RPC port used by `tests/`; upstream `freecad-mcp` targets `9875` |
| `UVX_EXE` | *(empty)* | Optional explicit path to `uvx.exe` (auto-resolved and saved by `setup.ps1`) |
| `FREECAD_MCP_UPSTREAM_DIR` | `upstream` | Local directory for the upstream git checkout |
| `FREECAD_MCP_UPSTREAM_REF` | `v0.1.34` | Pinned git tag or commit SHA of `neka-nat/freecad-mcp` |
| `FREECAD_MCP_PACKAGE_SPEC` | `freecad-mcp==0.1.34` | Pinned PyPI package spec executed by `uvx` |
| `FREECAD_MCP_ONLY_TEXT` | `false` | When `true`, passes `--only-text-feedback` (omits viewport images) |
| `FREECAD_MCP_RESTRICTED` | `false` | When `true`, passes `--restricted` (disables Python/headless/FEM execution) |
| `FREECAD_MCP_TOKEN` | *(empty)* | Optional Bearer token inherited via env var by `freecad-mcp` & smoke tests |

---

## MCP Client Configuration

`setup.ps1` generates `mcp-client-config.generated.json` with your exact local path. You can also copy a template from [`examples/`](examples/) and replace `<PATH_TO_REPO>` with your clone path (use forward slashes):

```json
{
  "mcpServers": {
    "freecad": {
      "command": "powershell",
      "args": [
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        "<PATH_TO_REPO>/run-mcp-stdio.ps1"
      ]
    }
  }
}
```

| Client | Where to Configure | Template |
|---|---|---|
| **Cursor** | `.cursor/mcp.json` (project or user level) | [`examples/cursor-mcp.json`](examples/cursor-mcp.json) |
| **LM Studio** | **Program -> Install -> Edit mcp.json** (enable tool calling in chat) | [`examples/lm-studio-mcp.json`](examples/lm-studio-mcp.json) |
| **Claude Desktop** | `%APPDATA%\Claude\claude_desktop_config.json` | [`examples/claude-desktop-mcp.json`](examples/claude-desktop-mcp.json) |
| **VS Code** | Copilot / Continue / Cline `mcpServers` settings | Same JSON block as above |
| **Claude Code (CLI)** | `claude mcp add freecad -- powershell -NoProfile -ExecutionPolicy Bypass -File "<PATH_TO_REPO>/run-mcp-stdio.ps1"` | — |

> **Transport note:** This bridge targets **local `stdio`** (`run-mcp-stdio.ps1`). Upstream `neka-nat/freecad-mcp` also supports `--transport streamable-http` and `sse` if you ever need HTTP transport.

---

## Verification & Smoke Tests

### 1. Offline unit tests (no FreeCAD instance required)

```powershell
python -m unittest discover -s tests -p "test_env_loader.py" -v
```

### 2. Connectivity & MCP tool discovery (requires FreeCAD + RPC Server running)

```powershell
# XML-RPC ping only (no extra Python packages required)
python tests/test_connection.py --rpc-only

# Full XML-RPC + MCP stdio handshake & tool list (uses uv to provide the mcp client package)
uv run --with mcp python tests/test_connection.py
```

### 3. End-to-end cylinder creation test

```powershell
python tests/test_create_cylinder.py
```

Creates `MCP_Cylinder` (radius `10 mm`, height `20 mm`) in `MCPTest` or the active document. Pass `--help` for custom dimensions or `--doc-name`.

### 4. Example prompt

> Create a cylinder 20 mm diameter and 10 mm height in FreeCAD. Use MCP tools only.

---

## Security Summary

- FreeCAD runs on your **host OS** with access to your local files; `execute_code` runs Python inside FreeCAD.
- Keep `FREECAD_RPC_HOST=localhost` and work on **copies** of CAD files.
- Set `FREECAD_MCP_RESTRICTED=true` if you want to block arbitrary Python/headless/FEM execution.
- Read [SECURITY.md](SECURITY.md) before modifying host bindings or authentication settings.

---

## Troubleshooting

| Symptom | Cause / Fix |
|---|---|
| `RPC unreachable at localhost:9875` | Open FreeCAD -> **MCP Addon** workbench -> **Start RPC Server** |
| `'uvx' executable not found` | Install `uv` and run `.\setup.ps1 -Force` so `UVX_EXE` is saved in `.env` |
| Tools appear but LLM does nothing | Enable tool/function calling in your MCP client and pick a tool-capable model |
| Addon not visible in FreeCAD 1.1 | Verify `FREECAD_MOD_DIR` in `.env` points to `%APPDATA%/FreeCAD/v1-1/Mod` |
| `FREECAD_MCP_RESTRICTED=true` test error | Expected: `test_create_cylinder.py` uses `execute_code`, which restricted mode disables |

---

## Repository Layout

```text
.
├── .env.example                 # Generic configuration template (copy to .env)
├── .editorconfig                # Formatting and line-ending rules
├── .gitignore                   # Ignores .env, upstream/, generated configs, caches
├── LICENSE                      # MIT License
├── README.md                    # Project documentation
├── SECURITY.md                  # Threat model & hardening guide
├── launch-freecad.ps1           # Launches FreeCAD using FREECAD_EXE from .env
├── run-mcp-stdio.ps1            # Stdout-clean MCP stdio wrapper for uvx freecad-mcp
├── setup.ps1                    # Pinned upstream addon installer & uvx prefetcher
├── scripts/
│   └── common.ps1               # Shared .env parser, path expansion, and host helpers
├── examples/
│   ├── claude-desktop-mcp.json  # Claude Desktop client template
│   ├── cursor-mcp.json          # Cursor client template
│   └── lm-studio-mcp.json       # LM Studio client template
└── tests/
    ├── env_loader.py            # Shared .env loader & timeout/auth XML-RPC transport
    ├── test_connection.py       # XML-RPC ping & MCP stdio tool-list smoke test
    ├── test_create_cylinder.py  # End-to-end FreeCAD geometry smoke test
    └── test_env_loader.py       # Offline unit tests for env_loader
```
