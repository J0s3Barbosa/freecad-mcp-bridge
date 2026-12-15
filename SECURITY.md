# Security Policy & Threat Model

## Architecture & Trust Boundary

This repository provides a **local Windows bridge** between MCP clients (Cursor, LM Studio, Claude Desktop, Claude Code, VS Code) and [neka-nat/freecad-mcp](https://github.com/neka-nat/freecad-mcp) running inside a **host-resident FreeCAD 1.1+ GUI process**.

```text
MCP Client (stdio)
   │
   ▼  PowerShell wrapper (run-mcp-stdio.ps1)
uvx freecad-mcp==<pinned>
   │
   ▼  Cleartext HTTP XML-RPC (localhost:9875)
FreeCAD GUI + FreeCADMCP Addon  <-- Full host filesystem & user privileges
```

Unlike containerized MCP servers, **FreeCAD runs directly on your Windows host** with your user account's permissions.

---

## Key Risks to Understand

1. **Arbitrary Python Code Execution (`execute_code` / `execute_code_headless`):**
   - By default, `freecad-mcp` allows an LLM (or any local process able to reach the XML-RPC port) to execute arbitrary Python inside FreeCAD.
   - **Untrusted CAD files or prompt injection** in external prompts/documents could trigger unintended file or system actions.
2. **Unencrypted Loopback XML-RPC (`http://localhost:9875`):**
   - XML-RPC traffic is unencrypted HTTP.
   - Never bind or forward port `9875` to `0.0.0.0` or untrusted LAN/WAN interfaces unless protected behind an authenticated encrypted tunnel.
3. **Local Multi-User / Same-Host Exposure:**
   - Any process running under the same host can connect to `localhost:9875`.
4. **Supply Chain Drift:**
   - Running unpinned `uvx freecad-mcp` or `git pull` on `main` automatically pulls new upstream code into your host environment.

---

## Hardening Controls in This Repository

- **Pinned Upstream & Package Versions:** `.env.example` pins both `FREECAD_MCP_UPSTREAM_REF` and `FREECAD_MCP_PACKAGE_SPEC` (default `v0.1.34` / `freecad-mcp==0.1.34`). Update intentionally after reviewing upstream changes.
- **Optional Restricted Mode (`FREECAD_MCP_RESTRICTED=true`):** Passes `--restricted` to `freecad-mcp`, disabling arbitrary Python execution (`execute_code`), headless execution, and FEM analysis. (Requires corresponding restricted configuration in the FreeCAD addon.)
- **Optional Bearer Token (`FREECAD_MCP_TOKEN`):** Passed strictly via process environment variables—never via command-line arguments—so secrets are not exposed in process listings.
- **Loopback Guard:** `run-mcp-stdio.ps1` emits a warning to `stderr` if `FREECAD_RPC_HOST` is set to a non-loopback address without `FREECAD_MCP_TOKEN`.
- **Zero Secrets or Machine Paths in Git:** `.env`, `upstream/`, and `mcp-client-config.generated.json` are gitignored.

---

## Recommended Operational Practices

1. **Work on copies** of CAD models rather than irreplaceable production files.
2. **Keep `FREECAD_RPC_HOST=localhost`** and stop the FreeCAD RPC server when not actively modeling.
3. **Use a local LLM** (e.g., via LM Studio) when CAD geometry, filenames, or prompts must not leave your machine.
4. **Enable `FREECAD_MCP_RESTRICTED=true`** if you only need declarative object creation/inspection tools.
5. **Audit upstream diffs** before bumping `FREECAD_MCP_UPSTREAM_REF` and `FREECAD_MCP_PACKAGE_SPEC`.

---

## Reporting a Vulnerability

- For issues in **these Windows wrapper/setup scripts**, please open a private security advisory or issue in this repository without posting active secrets or private paths.
- For vulnerabilities in the **MCP server or FreeCAD addon itself**, report directly to [neka-nat/freecad-mcp](https://github.com/neka-nat/freecad-mcp/security).
