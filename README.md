# rex-mesh-mcp

A Zig gateway for observing Rex servers, sessions, tabs and terminal panes over
MCP Streamable HTTP. It uses Rex's local server and configured remotes and is
designed for private Tailscale access from clients such as Grok Bot. The default
is read-only. Start the gateway with `--allow-pane-input` to enable
[`send_message` for existing panes](docs/commands.md).

## Rex prerequisite

The minimum supported version is **Rex Server 1.0.2**, including
**1.0.2-preview.1**, which reports **API revision 37**. This applies to the
local server and configured remotes.
On the gateway host, use the `rex` executable from the same Rex installation
for both the server and the gateway's CLI calls.

Finish active work in Rex panes before upgrading. A server restart ends the
programs running in its panes. [Rex upgrade behavior](https://www.superlogical.com/rex/docs/linux/upgrading)

### Linux

For a package install, select the Preview channel with the official installer.

```sh
curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh -s -- --channel preview
```

If you installed the binary directly into `/usr/local/bin`, add `--tarball` to
update that executable in place. Restart Rex using your existing service or
launcher if the old server is still running. [Linux installation guide](https://www.superlogical.com/rex/docs/linux/installation)

### macOS

Install [Rex for Mac](https://www.superlogical.com/rex/download) and choose
**Preview** in **Settings → Server → Server Version**. If you also need the
app preview, choose **Preview** in **Settings → General → App Version**.
Rex for Mac 1.0.1-preview.1 (build 2304) bundles Rex Server 1.0.2-preview.1.
[Mac settings](https://www.superlogical.com/rex/docs/reference/mac-settings#server-version) ·
[Mac release notes](https://www.superlogical.com/rex/changelog?platform=mac)

Open a new local Rex tab after the update. Rex exposes the server's executable
as `"$REX_BIN_DIR/rex"` in that tab. If your shell resolves `rex` elsewhere or
you launch the gateway from a supervisor, pass the installed executable's
absolute path with `--rex`. [Rex CLI path](https://www.superlogical.com/rex/docs/automate/cli#path)

### Verify the installation

Use the same `rex` executable for these checks and for the gateway.

```sh
rex version
rex --autostart=false server status
rex send --help
```

Use the status output to check the running server version and API revision.
The help output should include `--submit`, which the gateway uses for pane input.

## Build and run

Build with Zig 0.16.0.

```sh
zig build -Doptimize=ReleaseSafe
zig-out/bin/rex-mesh-mcp --bind 127.0.0.1 --port 8081
zig build test
```

The MCP URL is `http://127.0.0.1:8081/mcp`. `GET /healthz` checks the
process. Tests use Python 3 and a synthetic Rex CLI on loopback sockets.

Cross-builds for macOS use the same Zig version:

```sh
zig build -Dtarget=aarch64-macos -Doptimize=ReleaseSafe --prefix zig-out/macos-arm64
zig build -Dtarget=x86_64-macos -Doptimize=ReleaseSafe --prefix zig-out/macos-x86_64
```

Each binary is in its prefix's `bin/` directory and targets macOS 13 or later.
The Apple Silicon binary was tested on a Mac. Host discovery and session
listing matched Rex for the local server and reachable configured remotes. An
unreachable remote returned a tool error. The systemd deployment guide applies
to Linux.

| Tool | Arguments | Result |
| --- | --- | --- |
| `list_hosts` | None | `@local` and configured Rex remotes. |
| `list_sessions` | `host` | Session IDs and labels for that host. |
| `inspect_session` | `host`, `session_id` | Rex session layout and pane IDs. |
| `capture_pane` | `host`, `session_id`, `block_id` | Plain text, capture time in Unix milliseconds and a truncation flag. |
| `pane_process` | `host`, `session_id`, `block_id` | Available process metadata reported by Rex. |
| `send_message` (opt-in) | `host`, `session_id`, `block_id`, `message` | Submit one line of text to an existing pane. |

Use exact host selectors and full IDs from the tool results. `list_hosts`
reports configured entries as Rex lists them, including multiple entries for
the same server. It does not probe availability. Check individual hosts with
`list_sessions`. Direct HTTPS and Unix-socket remotes are supported.
SSH-only remotes appear as unsupported because Rex's SSH transport can start a
server. Captures run on request and may return the first part of Rex's output.
Rex limits the captured text to a 32 KiB JSON-encoded chunk. The gateway also
limits request bodies to 16 KiB, Rex stdout to 256 KiB, and encoded MCP responses
to 1 MiB. It serves up to eight connections at a time with an eight-second
deadline per connection and a three-second limit on each Rex invocation.

See [deployment](docs/deployment.md) for private network access and systemd,
[requirements](docs/requirements.md) for scope, and the [MIT License](LICENSE)
for license terms.
