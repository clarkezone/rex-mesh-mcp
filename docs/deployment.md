# Deploy on a private tailnet

Install the [required version of Rex](../README.md#rex-prerequisite) and run
the gateway as the same Linux user that runs the local Rex server. Use a
dedicated, unused port and grant only the MCP client devices that need it.
Start with a loopback smoke test before installing the user service.

## Tailnet access

Use the [iCloud Mail MCP access pattern](https://github.com/clarkezone/icloud-mail-mcp/blob/main/docs/spec.md#3-restricted-network-identity-and-deployment-gate--r3).
For Grok Bot, enroll the device untagged and confirm the `custom:grokbot` posture
attribute is present and true. Scope the gateway grant to that posture and the
gateway's exact destination address and TCP port. Review existing grants and
SSH rules for broader matches. Tailscale grants are additive, so a narrow grant
does not override an existing broad grant. Retain existing intended services.
See the [Tailscale policy syntax](https://tailscale.com/docs/reference/syntax/policy-file)
and [device posture documentation](https://tailscale.com/docs/features/device-posture).

Before sharing the endpoint, confirm the bot can reach the gateway and cannot
reach direct Rex, SSH or unrelated known-listening ports. Repeat after
disconnecting and re-enrolling the bot. Test the expected access of human
devices and existing services. The gateway uses network access control alone.
Admitted clients can read terminal output and any secrets it contains.

## User service

Build with `zig build -Doptimize=ReleaseSafe`. Install these files as the Rex user:

```sh
install -D -m 0755 zig-out/bin/rex-mesh-mcp ~/.local/bin/rex-mesh-mcp
install -D -m 0755 deploy/wait-address.sh ~/.local/libexec/rex-mesh-mcp-wait-address
install -D -m 0644 deploy/rex-mesh-mcp.service ~/.config/systemd/user/rex-mesh-mcp.service
install -d -m 0700 ~/.config/rex-mesh-mcp
```

Create `~/.config/rex-mesh-mcp/gateway.env` with mode 0600. Set `REX_MCP_REX` to
the absolute path of the `rex` executable from your server installation. The
host must match the authority in the client's URL, including the port. Use
`tailscale ip` to look up the assigned bind address.

```ini
REX_MCP_INTERFACE=tailscale0
REX_MCP_BIND=<assigned Tailscale IP>
REX_MCP_PORT=8081
REX_MCP_HOST=gateway.example:8081
REX_MCP_REX=<absolute path to the rex executable>
```

Then load and start the service:

```sh
systemctl --user daemon-reload
systemctl --user enable --now rex-mesh-mcp.service
systemctl --user status rex-mesh-mcp.service
```

If the service needs to run after logout or before login, enable lingering for
that user according to your system's policy. The unit waits for the configured
address and retries a failed start. Stop or restart only
`rex-mesh-mcp.service` when changing the gateway. Check `GET /healthz`, then use
the MCP client to discover tools and read a test session. Health checks only
verify the gateway process. If a remote is unavailable, check the existing Rex
configuration as the service user.
