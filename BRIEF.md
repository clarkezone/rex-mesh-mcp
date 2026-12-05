# Brief: Rex mesh MCP gateway for Grok Bot

Written 2026-12-05 by the Claude Code session on the MBP that did the research
below. You are the first agent in this new project directory. Nothing is built yet.

## The goal

James wants Grok Bot to observe and control his Rex "mesh": the Rex servers on his
machines, and the sessions, tabs and panes (mostly coding agents) running in them.
Example of the end state: from Grok Bot he asks what the agents on the Mac Studio
are doing, reads a pane's output, and types a follow-up into one of them.

Grok Bot runs in xAI's cloud. It can only call MCP servers over Streamable HTTP.
It reaches private services through its Tailscale plugin, which joins the tailnet
as a device. That exact path already works for the iCloud Mail MCP server on this
machine, so this project is "do for Rex what icloud-mail-mcp did for mail".

## What you are asked to do now

Write requirements, not code. Produce `docs/requirements.md` in this directory.
It should be grounded in how the existing iCloud Mail MCP project was specified,
built, secured and deployed, so that this project inherits what worked and
avoids what went wrong there. For each requirement, say where it comes from: a
specific iCloud Mail doc or decision, a Rex API fact, or a new need of this
project. Mark anything you are inferring.

Finish with a short list of open questions that only James can answer, each with
your recommendation. Then stop and summarise in the terminal. He will review
before any design or implementation starts.

## Prior art to read first

1. The iCloud Mail MCP checkout at `~/src/icloud-mail-mcp` (sibling of this
   directory). Read `AGENTS.md`, `AGENTS.override.md`, `README.md`, and
   `docs/spec.md`, `docs/implementation.md`, `docs/review-resolutions.md`.
   Treat it as read-only reference. Do not edit, build or restart anything there;
   its service is live and Grok Bot uses it.
2. AI Core memory (your `ai-core` MCP server), under
   `projects/Clarkezone/iCloud-Mail-MCP/`: `README`, `current-state`,
   `decisions`, `setup`, `adversarial-review`. `current-state` holds the
   deployment and Tailscale history that the repo docs leave out.
3. AI Core memory `projects/rust-mcp-pingback/`: the echo server that first
   proved Grok Bot to tailnet connectivity (rmcp, Tokio, Axum, Streamable HTTP).
4. AI Core memory `Setup/Rex/README.md` and `Setup/Rex/Machine Remotes.md`: how
   the Rex machines are set up and which ones exist.

What I took from those, so you can check it rather than rediscover it:

- Transport pattern: Rust, rmcp + Axum, Streamable HTTP, bound to the Tailscale
  address only, Host/Origin checks, no Funnel, no Tailscale Serve.
- Access control was deliberately at the network layer, not application auth.
- Tailscale policy: a posture `custom:grokbot == true` identifies Grok Bot
  devices; one grant lets that posture reach the mail server's tailnet IP on
  tcp:8080 only; `defaultSrcPosture` keeps other rules to human devices.
- Do not tag Grok Bot nodes. Tagging disconnects them (cursor/plugins#1140).
  The bot joins as an untagged device owned by James's user.
- Deployment: release binary in `~/.local/bin`, systemd user unit, linger on,
  `ExecStartPre` waits for the tailscale0 address, `Restart=on-failure`.
- Publication gate: branch-only pushes, noreply identities, no public PRs, and
  no tailnet identifiers, account values or credentials in source or memory.

## What is known about the Rex side

I verified these today against live Rex 1.0.1 servers. A Rex server documents
its own API; on this machine you can read it without any network setup:

```sh
rex api list                      # every method, one line each
rex api describe session.view     # one method in full
rex skill show                    # the agent guide to the rex CLI
```

The same reference is served over HTTP by each server at `/llms.txt` (full
protocol) and `/api/help` (every method with JSON Schema for arguments and
results).

- Grok Bot cannot call Rex directly. The control API is a WebSocket at
  `GET /api/control` (subprotocol `rex.control.v1`), one JSON object per text
  message: the client sends `hello`, gets `welcome`, then sends `request`
  messages and receives `response` and `event` messages. A plain GET returns
  426 and POST returns 405. Pane output streams over further WebSockets at
  `/api/data`. Only `/api/help` and `/llms.txt` answer plain HTTP.
- So a gateway is required: MCP over Streamable HTTP on the outside, Rex on the
  inside. One gateway can serve the whole mesh, because a Rex server keeps a
  host list and the CLI reaches other machines with `rex -S <label> ...`.
- Rex authenticates callers by Tailscale identity, and a personal server admits
  the Tailscale user who owns it. A local process reaches it over a Unix socket
  as the account owner.
- The API is broad and includes destructive methods, for example `server.stop`,
  the `server.tailscale.*` methods and `server.pairing.*`. Typing into a pane is
  equivalent to a shell on that machine.
- `server.config_reload` only works over the local Unix socket.
- The `rex` CLI already wraps the API (`ls`, `session inspect`, `capture`,
  `send`, `send-key`, `run`, `window new`, `split`, `cp`). Wrapping the CLI and
  speaking the WebSocket protocol directly are both plausible designs. I have
  not evaluated them against each other; that is for the design stage, but the
  requirements should not rule either out by accident.

## Where this differs from the mail project, and what I am unsure of

Please treat these as the areas that most need careful requirements.

- Blast radius. The mail server exposed one mailbox, read-only by default.
  This gateway can type commands into terminals on every machine in the mesh.
  The mail project chose network-only access control; whether that is still
  enough here is an open question for James, not something to assume.
- Identity. Because Grok Bot's device is owned by James's user, a Rex server
  may admit it directly at the network level. I have not tested this. It
  matters for what the Tailscale policy must restrict.
- Read versus write. The mail project made reads the default and sending an
  explicit opt-in with its own config. Something similar (observe-only by
  default; typing, running and closing as a separate opt-in) seems likely to
  fit, but I have not validated it against the Rex method list.
- Port and policy. The existing grant covers tcp:8080 on this host, which the
  mail server occupies. A second service needs a decision on port and a policy
  change. Do not make or propose-and-apply policy changes; record the need.
- Events and streaming. Rex pushes events and streams pane output. Whether
  Grok Bot needs anything beyond request/response tool calls is unknown.
- Which machine hosts the gateway, and how it behaves when a mesh machine is
  asleep or unreachable (two of the six were unreachable today).

## Constraints

- Requirements only. No implementation, no Cargo project, no service, no port
  opened, no Tailscale or Rex configuration changed.
- Do not touch `~/src/icloud-mail-mcp` or its running service.
- Do not create a remote repository or push anything. If you run `git init`
  here, use a noreply identity as that project's `AGENTS.md` requires.
- Keep real tailnet hostnames, IPs, account names and credentials out of every
  file you write. Refer to machines by role or label (for example
  `omarchy-dev-2`, `mac-studio`).
- Do not send input to other Rex panes or sessions while researching. Read-only
  `rex` commands are fine.

## When you are done

Add a project entry to AI Core memory under `projects/Clarkezone/` following the
layout the iCloud Mail project uses (`README`, `current-state`, `decisions`),
with the goal, a pointer to this brief's findings, and the state "requirements
drafted, awaiting review". Then report in the terminal: what you wrote, the open
questions, and anything in this brief you found to be wrong.
