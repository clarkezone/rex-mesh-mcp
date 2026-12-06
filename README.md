# rex-mesh-mcp

A read-only Zig gateway for observing Rex servers, sessions, tabs and terminal
panes over MCP Streamable HTTP. It uses Rex's local server and configured remotes
and is designed for private Tailscale access from clients such as Grok Bot.

## Build and run

Requires Linux, Zig 0.16.0 and a running Rex server with the Rex 1.0.1 CLI. The
gateway uses Zig's standard library and the installed Rex CLI.

```sh
zig build -Doptimize=ReleaseSafe
zig-out/bin/rex-mesh-mcp --bind 127.0.0.1 --port 8081
zig build test
```

The MCP URL is `http://127.0.0.1:8081/mcp`. `GET /healthz` checks the
process. Tests use Python 3 and a synthetic Rex CLI on loopback sockets.

| Tool | Arguments | Result |
| --- | --- | --- |
| `list_hosts` | None | `@local` and configured Rex remotes. |
| `list_sessions` | `host` | Session IDs and labels for that host. |
| `inspect_session` | `host`, `session_id` | Rex session layout and pane IDs. |
| `capture_pane` | `host`, `session_id`, `block_id` | Plain text, capture time in Unix milliseconds and a truncation flag. |
| `pane_process` | `host`, `session_id`, `block_id` | Available process metadata reported by Rex. |

Use exact host selectors and full IDs from the tool results. Check individual
hosts with `list_sessions`. Direct HTTPS and Unix-socket remotes are supported.
SSH-only remotes appear as unsupported because Rex's SSH transport can start a
server. Captures run on request and may return the first part of Rex's output.
Rex limits the captured text to a 32 KiB JSON-encoded chunk. The gateway also
limits request bodies to 16 KiB, Rex stdout to 256 KiB, and encoded MCP responses
to 1 MiB. It serves up to eight connections at a time with an eight-second
deadline per connection and a three-second limit on each Rex invocation.

See [deployment](docs/deployment.md) for private network access and systemd,
[requirements](docs/requirements.md) for scope, and the [MIT License](LICENSE)
for license terms.
