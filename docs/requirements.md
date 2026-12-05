# Requirements

Status: draft for review. V1 is a read-only gateway written in Zig.

## Goal

Let an MCP client such as Grok Bot see what is running across a user's Rex
servers: list machines and sessions, inspect tabs and panes, and read terminal
output. A tab is a Rex window; a pane is a Rex block.

The gateway translates MCP Streamable HTTP requests into Rex operations. Keep it
small: reuse Rex discovery, identifiers and results rather than build another
mesh-management system.

## V1 requirements

Origins: **Scope** means an explicit project decision; **Rex** means existing Rex
behavior; **Mail** means a lesson from the iCloud Mail MCP reference; **Proposed**
means a requirement inferred for this gateway. Public references are below.

| ID | Requirement | Origin |
| --- | --- | --- |
| R1 | Implement the gateway in Zig. Expose MCP discovery and read tools over Streamable HTTP at `/mcp`, compatible with Grok Bot. | Scope |
| R2 | List the local Rex server and all remotes configured on the gateway host. Use Rex's host list; require no separate gateway enrollment or per-host approval. | Scope, Rex |
| R3 | List sessions, inspect their tabs/panes and available process metadata, and capture pane output as plain text. All sessions and terminal data on those hosts are in scope, subject to existing Rex permissions. Report unknown status honestly. | Scope, Rex |
| R4 | V1 must not type, press keys, run commands, create/close resources, change focus/layout, or administer Rex. Forward only supported read operations; do not expose unrestricted method or shell execution. | Scope; Mail read-only boundary |
| R5 | Keep the Rex adapter thin. Use the CLI or direct protocol, whichever meets these requirements with less code and fewer dependencies. Preserve Rex identifiers and useful result fields; add only what MCP needs. | Scope |
| R6 | Identify the host and full resource ID in requests/results. Reject missing, ambiguous or stale targets; never silently fall back to a different host or focused pane. | Rex; Proposed targeting safeguard |
| R7 | Report unreachable or unsupported hosts individually while returning results from reachable hosts. Discovery must not wake machines, start servers or change configuration. | Proposed reliability/read-only safeguard |
| R8 | Use Tailscale network access control without an application login. Bind to a configured Tailscale address and dedicated configurable port; loopback is allowed for development. Validate Host and supplied Origin. Do not enable public exposure, Funnel or Serve. | Scope; Mail transport/access pattern |
| R9 | Document a policy that permits the MCP client to reach the gateway while restricting unintended direct Rex/SSH access. Verify initial connection and reconnect behavior. Document Grok Bot posture-based enrollment without tagging its devices. | Mail enrollment lesson |
| R10 | Set finite request, capture, response and wait limits. Report truncation explicitly; include capture time and do not imply complete history. Timeouts/cancellation must release work rather than leave an accumulating queue. A smaller MCP response must not hide an unlimited upstream read. | Mail resource/cancellation lessons |
| R11 | Return clear errors for invalid input, unavailable targets and unsupported operations. Do not log terminal contents, requests, credentials or raw upstream errors, including through dependency debug logs. Captured text is data, not instructions for the gateway. | Mail logging lesson; Proposed error contract |
| R12 | Provide a Linux user-service setup with a stable binary, startup after the Tailscale address is ready, restart on failure and graceful shutdown. Use a separate port; do not change unrelated services or stop Rex sessions when the gateway stops. | Scope; Mail deployment pattern |
| R13 | Release under the MIT License. Keep documentation usable without private notes or a particular user's setup. Use synthetic examples and keep credentials/deployment configuration outside the repository. Document supported Zig/Rex versions and build/test commands before releasing code. | Scope; Proposed release documentation |

Everyone admitted by the network policy can read the exposed terminal data.
Read-only access prevents changes; it does not hide secrets printed in terminals.
The operator accepts that data exposure when enabling the gateway.

## Zig implementation direction

The equivalent of the earlier Rust stack is a Zig MCP library with an HTTP
transport, plus a small Rex adapter. Start by evaluating a CLI wrapper to avoid
reimplementing Rex's protocol. A community [Zig MCP SDK](https://github.com/PaytonWebber/zig-mcp-sdk)
advertises Streamable HTTP support; it is a candidate, not a selected dependency.
Check protocol compatibility, limits and security behavior with Grok Bot before
choosing it. There is no requirement to recreate Tokio or Axum in Zig.

## Monitoring options

| Option | What the user gets | Cost or limitation |
| --- | --- | --- |
| Capture on request | Ask what is happening; receive the current output. | Simplest. Nothing updates until another call. |
| Repeated captures | The client calls again at intervals or during a task. | Fresher information, but more calls and repeated text. Depends on client scheduling. |
| Live events/output | The gateway follows Rex and forwards updates to the client. | Requires client support, persistent connections, bounded buffers and handling missed updates. It does not by itself make the assistant monitor in the background. |

**Recommendation:** start with captures on request; permit clients to repeat them.
Add live monitoring only if a client workflow needs it and supports it. Streamable
HTTP is the MCP transport; its name does not require continuous terminal streaming.
This remains the one scope choice awaiting confirmation.

## Acceptance

Before calling V1 ready, demonstrate:

- Grok Bot lists hosts/sessions, inspects a pane and reads its output over MCP.
- Tests of actual forwarded Rex operations show no writes, server autostart or
  wrong-host fallback; unknown methods cannot bypass the read-only boundary.
- An unavailable host does not hide reachable ones; oversized captures and stalled
  requests obey documented limits and produce clear results.
- Synthetic terminal/credential strings never appear in logs, including errors.
- Network checks allow the intended endpoint and deny known-listening unintended
  services, including after client re-enrollment. Service restart preserves Rex
  sessions and unrelated services.

Use synthetic tests first. Choose numeric limits and exact tool schemas during
design. V1 does not need a database, mutation journal, custom resource handles,
transactional snapshots or a control-approval system.

## References

- [Rex Server API](https://www.superlogical.com/rex/docs/automate/server-api.md):
  server-provided method descriptions, schemas and resource identifiers.
- [MCP Streamable HTTP](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports):
  transport and Origin validation; verify the protocol version used by the client.
- [iCloud Mail MCP specification](https://github.com/clarkezone/icloud-mail-mcp/blob/main/docs/spec.md)
  and [review resolutions](https://github.com/clarkezone/icloud-mail-mcp/blob/main/docs/review-resolutions.md):
  read-only operations, bounded work, safe logs and enrollment verification.
