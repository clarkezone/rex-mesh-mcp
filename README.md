# rex-mesh-mcp

A planned Zig MCP gateway for observing Rex servers, sessions, tabs and terminal
panes over a private Tailscale connection. V1 is read-only and targets Grok Bot,
while using standard MCP Streamable HTTP.

**Status: requirements under review. No implementation is available.**

- [Requirements and monitoring options](docs/requirements.md)
- [Project brief](BRIEF.md)
- [Requirements review](docs/requirements-review.md)

The gateway uses the local Rex server's configured remotes. It does not require
a separate host registry. Public source does not make the runtime endpoint public.

License selection is pending; no open-source license has been granted yet.
