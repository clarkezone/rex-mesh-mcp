# Project brief

Build a small Zig gateway that lets an MCP client observe a Rex mesh over
Streamable HTTP. The first client is Grok Bot; the service is private over
Tailscale.

V1 is read-only: discover the local server and its configured remotes, list
sessions, inspect tabs/panes and read terminal output. Reuse Rex's existing
capabilities and keep the adapter minimal. Control is outside V1.

The [requirements](docs/requirements.md) are the current scope. This project is
at the requirements-review stage; implementation and deployment have not begun.
Use the public Rex and MCP documentation and the iCloud Mail MCP project's
transport, logging and resource-limit lessons as references.

Repository documentation must work for any user. Keep personal deployments,
private research notes, machine inventories and credentials out of source.
