# Rex mesh MCP gateway requirements

Draft for James's review, 2026-12-05. **Requirements drafted, awaiting review.**

Publication update, 2026-12-05: James has authorized creating and pushing the
public GitHub project `clarkezone/rex-mesh-mcp` and mirroring these requirements
in AI Core for comments. This supersedes the brief's initial no-publication
constraint; design, implementation and deployment still await review.

## Purpose and authority

Let Grok Bot discover James's Rex machines, inspect sessions, tabs and panes,
read terminal output, and, when explicitly enabled, send a follow-up to a selected
agent. The gateway accepts MCP Streamable HTTP from Grok Bot over Tailscale and
mediates access to Rex. Observation is useful independently of control.

This document authorizes no implementation or deployment. `BRIEF.md` and the
current user instructions take precedence over reference material. Requirements
marked **inferred** are proposed adaptations for this project, not prior user
decisions. Choices reserved for James are at the end. CLI versus direct protocol
access remains a design decision.

## Evidence and source key

Repository references below are relative to the sibling `icloud-mail-mcp`
checkout; memory references are relative to the AI Core memory root. Section
names and dated entries identify the evidence without copying private values.

| Key | Source and relevant evidence |
| --- | --- |
| B | This project's [BRIEF.md](../BRIEF.md): goal, reported live Rex 1.0.1 findings, constraints and required review boundary. |
| M-A | Mail `AGENTS.md` and local `AGENTS.override.md`, LOCAL-PUBLICATION-GATE-1: default read boundary, optional writes, metadata privacy, authorization before publication. The override is a read-only reference; its private contents must not be copied into source. |
| M-R | Mail `README.md`: Streamable HTTP configuration, Host/Origin checks, posture isolation, stable release binary, systemd user service and explicit sending setup. |
| M-S | Mail `docs/spec.md` revision 0.5: sections 2–3 transport/enrollment; 5 typed contracts; 7/9 consistency/cursors; 8/10 resource bounds; 11 cancellation/reconnect; 12 read boundary; 13 logging; 14–15 operation/verification. |
| M-I | Mail `docs/implementation.md`: framing before parsing, bounded workers, restart invalidation, mandatory logging exclusions and synthetic wire/HTTP coverage. |
| M-V | Mail `docs/review-resolutions.md`: R1 upstream bounds, R2 SDK payload logging, R3 enrollment lifecycle, R4 cursor meaning, R5 membership consistency, R6 stale queued work; automated and live evidence are distinct. |
| A-M | Memory `projects/Clarkezone/iCloud-Mail-MCP/`: `README.md`, `decisions.md`, `setup.md`, `adversarial-review.md`, `current-state.md`. In particular: November 6 publication/privacy decisions; November 25 tagging diagnosis and reconnect lockup; November 26 applied posture policy, service and successful reconnect; November 29 attachment acceptance. |
| A-P | Memory `projects/rust-mcp-pingback/` README/current-state/decisions: Rust, rmcp, Tokio, Axum, direct private Streamable HTTP, actual Grok Bot round trip; early tagging and optional Serve ideas are historical. |
| A-R | Memory `Setup/Rex/README.md` and `Setup/Rex/Machine Remotes.md`: six candidate machine labels, mixed platforms, per-machine registration, separate CLI/app host lists, two historically unreachable machines, local-only config reload. |
| R-C | Installed Rex CLI 1.0.1, API revision 31 reported by `rex version`; its built-in skill guide and help for `api`, `capture`, `send`, `send-key`, `session inspect`. Inspected without sending terminal input. |
| R-D | Official [Server API documentation](https://www.superlogical.com/rex/docs/automate/server-api.md), read 2026-12-05: server-derived discovery/schema commands, session/block IDs and method availability. Public documentation does not establish the local server's exact capabilities. |

### Evidence limitations and reconciliation

- `rex api list` could not connect to the local Unix socket: this execution
  environment denied socket access. Consequently no live method list,
  `session.view` schema, `/api/help`, `/llms.txt` protocol or remote authorization
  behavior was independently reverified here. Protocol/authentication details
  attributed to B remain reported findings, pending the design-stage checks below.
  No workaround, server start, configuration change or remote input was attempted.
- The installed guide confirms tabs are Rex windows and panes are blocks; full
  IDs are safer than names/suffixes. `send` adds no newline; `send-key` is separate.
  `capture` can return screen and scrollback, with about 64 MiB retained by Rex.
- B's suggestion that one server's host list suffices needs qualification: A-R
  records different CLI/app host lists and incomplete registrations. One gateway
  remains plausible, but must have its own approved, reachable target inventory.
- R-C warns that an unreachable `REX_SERVER` address may fall back to the local
  server. This is a target-safety hazard, not proof that explicit `-S` has the same
  behavior. R-C also describes SSH access that can start a missing remote server.
- Old mail README/setup/review memory still says sending is unmerged or Grok Bot
  acceptance is pending. Later dated A-M entries record deployment, successful
  posture-based reconnect and attachments. They do not establish that every
  negative network probe or enrollment lifecycle gate passed.
- Mail spec section 2 permits private Serve as an alternative; A-P once proposed
  it too. B explicitly excludes Serve and Funnel for this project. The deployed
  direct-bind pattern is the relevant precedent. No substantive error in B's
  WebSocket claims was established; access to live API evidence was unavailable.

## Scope and capability boundary

Each numbered entry is a requirement. “Inherited” means the precedent directly
supports it; “inferred” means the behavior is proposed for Rex review.

| ID | Requirement | Origin and status |
| --- | --- | --- |
| S1 | Deliver a requirements document and project memory in this phase. Public repository creation/push and an AI Core requirements mirror are now authorized. Stop for review before architecture selection, code, listeners, services or policy/configuration changes. Keep the mail checkout/service untouched. | B plus James's 2026-12-05 publication/mirroring request; explicit. |
| S2 | Support host discovery/status, session enumeration, session layout inspection, pane metadata and bounded output capture. Results must identify the machine and resource observed, with observation time and explicit unavailable/unknown values. | B goal; R-C terminology; inferred result contract. |
| S3 | Default to observe-only. No input, keypress, command execution, resource creation/closure, focus/layout change or other mutation is allowed in this mode, including indirect block/client/Lua actions. Enforce the boundary beneath MCP handlers, not only through tool hints. | M-A, M-S §12 and A-M read-first decision; inferred adaptation pending Q1. |
| S4 | Make sending exact text and explicit keys to an existing selected pane the minimum proposed control capability. Text has no implicit Enter; embedded newlines/control bytes are still input and must never be classified as reads. Define allowed key forms and execution/submission semantics in the reviewed contract. | B goal; R-C `send`/`send-key`; inferred scope pending Q1. |
| S5 | Require private local opt-in and approved host/operation scope for control. An MCP caller cannot enable control, enlarge its scope or modify its configuration. Disabled operations are absent from discovery and rejected if called directly. | M-R optional sending; A-M November 6 SMTP decision; inferred Rex adaptation pending Q1/Q2. |
| S6 | Do not expose a generic Rex method, CLI command, shell, Lua, block-method or client-action passthrough. Use a finite reviewed allowlist; newly discovered API methods do not become tools automatically. | M-S §12 typed command boundary; B broad API/blast radius; inferred. |
| S7 | Exclude server shutdown, Tailscale administration, pairing, host registration, configuration reload, installation/upgrades, arbitrary file transfer, port/SSH-agent forwarding and app remote-control administration from the initial scope. Running commands, opening resources and closing panes/tabs/sessions need separately approved capability groups, not permission inherited from “type a follow-up.” | B destructive examples; R-C advanced operations; A-R reload restriction; inferred pending Q1. |
| S8 | Describe “what agents are doing” from observed metadata/output. Distinguish a reported program status from interpretation and unknown status; do not promise reliable semantic agent classification or job completion from a terminal title. | B use case; inferred new need. |

## Transport, identity and security

| ID | Requirement | Origin and status |
| --- | --- | --- |
| N1 | Use Rust with rmcp, Tokio and Axum for MCP Streamable HTTP interoperability. Provide a configured `/mcp` endpoint, compatible protocol negotiation and typed tool discovery/calls. Keep dependency versions/MSRV for design verification; the mail MIME dependency's Rust minimum is not automatically a Rex requirement. | B transport pattern; A-P; M-S §2/M-I; inherited direction. |
| N2 | Production listens only on the selected Tailscale address and a separately approved TCP port. Local synthetic development may use loopback. Reject wildcard/public exposure; do not use Funnel or Tailscale Serve. Port conflict must fail rather than replace mail or silently choose another interface/port. | B; M-R deployed pattern; inferred fail-safe behavior. |
| N3 | Validate HTTP Host and supplied Origin against explicit deployment configuration. Allow missing Origin for the non-browser client; reject unapproved supplied origins/hosts. Do not trust forwarded headers to bypass checks. | M-R, M-S §2; last clause inferred. |
| N4 | Treat network-only application access control as unresolved for this gateway. Document that every admitted principal receives the enabled gateway authority; an MCP session ID, resource handle or read-only annotation is not authentication. Additional application authentication/approval is neither silently assumed nor ruled out. | B blast-radius question; M-S §2 accepted mail boundary; inferred project decision pending Q2. |
| N5 | Before exposure, approve a least-privilege posture policy for the gateway's exact destination/port while preserving the mail endpoint. Exclude bot posture from additive broad grants and SSH rules; inspect rules with explicit source posture and other relevant grants/attributes. No policy is changed in this phase. | B port/policy constraints; M-R posture procedure; A-M November 26; inherited with new destination. |
| N6 | Do not tag Grok Bot devices. Verify the provider-controlled `custom:grokbot == true` attribute and restricted effective access from first enrollment through reconnect/replacement. Preserve human administration access. Historical manual tagging/echo success is not enrollment proof. | M-R; A-M November 25–26; M-S §3/M-V R3; inherited. |
| N7 | Explicitly deny Grok Bot direct access to Rex endpoints, Unix-socket proxies, SSH and other control paths. Test that the bot cannot bypass observe-only/control limits via its user-owned Tailscale identity. Gateway-to-Rex access must use the approved gateway identity and paths; the bot never supplies that identity. | B identity uncertainty; A-R endpoints; inferred critical bypass requirement. |
| N8 | Store deployment endpoints, identity/account values, credentials and any control state privately outside source/memory. Use restrictive ownership/permissions and protected loading where private configuration/state is required. MCP must not accept arbitrary endpoints/socket paths or credentials. Do not disable upstream identity/TLS checks or fall back to an insecure connection. | B privacy; M-S §4; M-I credentials; inferred upstream application. |
| N9 | Treat captured output, titles, labels and working directories as sensitive, untrusted data. Return only requested approved scope; do not execute instructions or fetch links found in output. Explain that observation discloses terminal data to Grok Bot and can reveal secrets even without control. Gateway boundaries do not guarantee that the assistant ignores malicious terminal text. | M-S §§8/13 untrusted data; A-M adversarial review; inferred Rex confidentiality boundary pending Q3. |

## Targeting and Rex compatibility

| ID | Requirement | Origin and status |
| --- | --- | --- |
| T1 | Resolve targets only from a locally approved host inventory with unique role labels. Reject unknown/ambiguous labels and caller-selected URLs; include the local host explicitly. Do not infer all six candidate machines are registered/reachable from the eventual gateway. | A-R registration tables; B whole mesh; inferred. |
| T2 | Use explicit host and full stable resource IDs. Before control, validate current host/session/window/block relationships and permitted target scope; stale, moved, missing or conflicting targets fail. Never use inherited environment, ID suffixes, current focus, default session or local-server fallback to choose a control target. | R-C targeting/defaults and `REX_SERVER` warning; M-V R4/R5 identity; inferred safety contract. |
| T3 | Compare expected and actual server identity before dispatching control, and bind resource references to their host and relevant server generation. If the API cannot establish enough identity, the adapter must fail safely; it cannot claim cross-host targeting protection from labels alone. | B shell-equivalent input; M-S §9 generation binding; inferred feasibility obligation. |
| T4 | Verify each supported server's protocol/capability/schema compatibility and read/write classification before enabling its operations. Unknown methods/block types or unsupported versions produce explicit unsupported results, not guessed calls. A missing method must not trigger an alternate mutating action. | B self-describing API; R-D server-specific discovery; R-C differing versions; inferred gate. |
| T5 | Keep the upstream adapter choice open: CLI wrapping and direct WebSocket access are candidates. Either must satisfy identical limits, identity, cancellation, error and control-outcome requirements. CLI subprocesses must use structured arguments, bounded output and sanitized environment; no interpolation through a shell. | B explicitly defers design; M-I bounded framing; inferred acceptance constraints. |
| T6 | Do not wake machines, autostart/install Rex, enroll nodes or change host lists as a discovery/read side effect. Account for CLI autostart and SSH behavior when choosing the adapter. Sleeping/unreachable hosts remain reported unavailable until they return or a human separately intervenes. | B read-only research; R-C global autostart/help and SSH guide; inferred runtime boundary. |

B reports control WebSocket `/api/control`, subprotocol `rex.control.v1`,
hello/welcome/request/response/event messages, output WebSockets `/api/data`,
HTTP-only help routes, owner-based Tailscale admission and local Unix-socket
access. These constrain feasibility but do not select a direct-protocol design.
The design review must obtain actual server help/protocol evidence before
claiming these behaviors are verified or publishing a method-to-tool mapping.

## Results, consistency and reliability

| ID | Requirement | Origin and status |
| --- | --- | --- |
| C1 | Publish exact input/output schemas, bounded fields, defaults, tool annotations and fixed error codes before handlers are implemented. Reject unknown/invalid arguments. Reads advertise read-only; control truthfully advertises mutation/destructive potential. Hints are advisory, never authorization. | M-S §5; B blast radius; inferred Rex contract. |
| C2 | Host summaries must retain partial success: each host has an independent observed status/time and fixed unavailable/unauthorized/unsupported category. One stalled host cannot prevent useful results from others. Never fabricate an empty mesh or empty session list after a failed enumeration. | B two unreachable machines; A-R; M-V R5; inferred. |
| C3 | Define inventory ordering and whether membership is a snapshot or live traversal. If paginated, bind continuation to host/resource/filter/representation and expiry; distinguish current values from fixed membership. Report deleted resources and stale references, and never advance past entries dropped solely for response budget. | M-S §§7/9; M-V R4/R5; inferred Rex adaptation. |
| C4 | Capture bounded plain text with observation time, representation, and explicit truncation/history availability. No implied complete history or execution transcript. If capture is chunked, all chunks must refer to the same bounded snapshot and preserve Unicode/byte progress; live scrollback changes must not silently mix snapshots. Prefer plain text over HTML/VT for the initial scope. | R-C capture formats/retention; M-V R1/R4; inferred. |
| C5 | Set reviewed numeric limits for HTTP input/serialized output, upstream frames/bytes, subprocess stdout/stderr, capture history, lists, queues, active work, caches, subscription lifetime and total per-call work. Enforce upstream bounds before allocation/parsing, not just by truncating the MCP result. Oversize operations yield an explicit bounded result/error. Do not copy mail-specific MIME limits. | M-S §§8/10; M-I; M-V R1; inferred resource contract; values deferred to design. |
| C6 | Give every admitted call one absolute deadline covering queueing, connect/auth, capture, decoding and response preparation. Bound concurrency per host and globally; reject overflow as busy. Skip canceled/expired queued jobs before upstream effects, release resources and discard uncertain connections. Bound subprocess/stream cleanup too. | M-S §11; M-V R6; inferred Rex adaptation. |
| C7 | Reconnect only within bounded retry/deadline budgets. Authentication/certificate failures must not produce login storms or insecure fallback. Backoff must eventually permit a new attempt when the dependency recovers and must not grow merely because requests arrive. Do not copy the mail bug where backoff consumed every request's deadline indefinitely. | A-M November 25 reconnect lockup; M-S §§4/11; inferred Rex adaptation. |
| C8 | Never blindly retry input, keys, creation, execution or closure after timeout/disconnect. Distinguish definitely not dispatched, Rex acknowledgement and outcome unknown; an acknowledgement is not proof that the agent processed input or a shell command succeeded. Cancellation after dispatch does not undo input. | A-M sending idempotency/unknown-outcome decisions; R-C timeout warning; inferred. |
| C9 | Before enabling control, define duplicate suppression and reconciliation across caller retries and gateway restarts. Reusing an operation ID with changed host/target/content must conflict. State the deduplication lifetime and any crash window; absent Rex transactional support, do not promise exactly-once terminal effects. Lost/corrupt required state must fail safely. The persistence mechanism remains for design. | M-R sending journal; A-M November 6 SMTP decision; inferred high-risk control requirement. |
| C10 | Provide useful bounded request/response observation without requiring continuous MCP subscriptions. Events/streaming, if later approved, need bounded buffers, cancellation, backpressure and explicit gaps/reconnect behavior; never replay input to recover an event gap. | B events question; M-V R1/R6; inferred initial scope pending Q5. |

## Operation, privacy and acceptance

| ID | Requirement | Origin and status |
| --- | --- | --- |
| O1 | Log only audited operational metadata: generated operation IDs, fixed operation/error/stage codes, counts and durations. Exclude terminal output/input, titles, commands, directories, endpoints, resource handles, credentials and raw upstream errors from all sinks/verbosity levels. SDK tracing and CLI diagnostics must not bypass this rule; sanitize before formatting. | M-S §13; M-I; M-V R2; A-M echo logging lesson; inferred terminal field exclusions. |
| O2 | Health reports gateway process/version/startup identity and enabled mode without contacting every host or changing Rex state. Distinguish process health from mesh readiness. An explicit bounded diagnostic can report host availability separately without printing private configuration. | M-S §14; M-R health; inferred Rex adaptation. |
| O3 | On an approved Linux host, inherit stable release installation under `~/.local/bin`, a systemd user unit, linger, bounded Tailscale-address startup wait, `Restart=on-failure` and restrictive file permissions. Document install/upgrade/rollback/revocation and graceful shutdown. Host selection remains open; a non-Linux host needs an equivalent reviewed supervisor. | B; M-R systemd recipe; A-M November 26 deployment; inferred portability/rollback. |
| O4 | Restart/shutdown must stop new work, cancel queued work, bound active cleanup and invalidate transient references. It must not stop Rex servers or their sessions/panes. Revoking control must prevent new control dispatch without relying on an MCP client's cached discovery. | M-S §§4/11; B protect running mesh; inferred. |
| O5 | Keep files/fixtures/memory free of actual tailnet hostnames/IPs, account names and credentials; use role labels and synthetic examples. Before any future authorized publication, check all outgoing authors/committers/content, use repository-local noreply identities and branch-only pushes. No public PR/hosted merge previews without verified safe generated metadata; no automatic account/repository remediation. | B; M-A publication gate; A-M November 6 privacy incidents; inherited. |
| O6 | Separate synthetic correctness, deployment policy assertions, actual remote network probes and Grok Bot end-to-end acceptance. Passing builds, health or local discovery proves none of the other gates. No live input acceptance test is authorized by this document. | B phase boundary; M-S §15; M-V; inherited distinction. |

Future implementation/release evidence must cover the following. These are
acceptance obligations, not tests performed during requirements drafting.

| Gate | Required evidence | Trace |
| --- | --- | --- |
| Observe-only and scope | Real HTTP MCP discovery/direct calls and captured upstream calls prove no mutating operation in default mode. Disabled/unknown methods and bypass routes fail; reads do not start servers or change app focus. | S3–S7, N7, T6; M-V read boundary/R3. |
| Target integrity | Duplicate labels, stale/deleted/moved panes, changed host identity, inherited environment and unreachable remote all fail safely; no fallback input reaches the local host. Verify identity races and document residual limits. | T1–T4; R-C; inferred. |
| Bounds and cancellation | Huge scrollback/frames, many resources, malicious lengths/Unicode/control sequences, stalled hosts, full queues and expired calls remain bounded. Canceled queued jobs issue no input; other hosts remain responsive. | C2–C7; M-V R1/R4–R6. |
| Control ambiguity | Synthetic downstream acknowledgement loss before/after dispatch, same-ID replay, changed-content conflict, crash/restart and state loss cannot silently repeat an action or claim completion. | C8–C9; A-M sending decisions; inferred. |
| Logging/privacy | Synthetic terminal/input/title/path/error/credential canaries are absent from every sink, SDK/subprocess error and maximum-verbosity path across success, failure, reconnect and cancellation. | N9, O1/O5; M-V R2. |
| Network isolation | Under separately approved deployment work: validate policy including deliberately failing assertions; remote probes from the actual bot reach the gateway and fail against known-listening forbidden Rex/SSH/other services on this and other hosts. Repeat after real node replacement and confirm human/mail access. A closed port is not denial proof. | N2/N5–N7; M-S §3; A-M November 26. |
| End-to-end and operations | From Grok Bot, list approved hosts, inspect a selected session, capture a selected pane, and report an unavailable host accurately. If separately authorized, send one agreed follow-up to a designated disposable pane and verify it without duplicate submission. Verify service recovery/startup ordering, graceful stop, upgrade/rollback and mail coexistence. | B goal; O2–O6; M-R; inferred Rex scenarios. |

## Open questions for James

1. **Which control capabilities and machines should the first release allow?**
   Recommendation: review an observe-only first deployment, then enable exact
   text/keys only for explicitly selected hosts/panes. Defer execution, creation,
   closure and administration to separate opt-ins. Typing alone still grants the
   effective authority of the receiving terminal/agent.
2. **Is network isolation plus private control opt-in enough, or must control
   have additional authentication or human approval?** Recommendation: retain
   the mail network pattern for observation; require an explicit security choice
   before control. Prefer human approval for initial control if Grok Bot can
   support it; otherwise keep control disabled until James accepts the admitted
   callers' shell-level authority. Authentication alone cannot constrain a
   compromised already-authorized bot.
3. **Which terminal data may Grok Bot receive?** Recommendation: start with
   approved hosts/sessions and bounded plain-text captures; exclude known
   sensitive sessions. Accept that arbitrary terminal output may contain secrets
   and reliable automatic redaction cannot be assumed.
4. **Where should the gateway run, and on which dedicated port?** Recommendation:
   use the existing always-on Linux mail host if its availability and Rex access
   are suitable, with a distinct configurable TCP port (candidate 8081, only after
   a collision check). Approve a narrow additive policy change preserving mail;
   do not reuse occupied 8080 or broaden direct bot access to Rex.
5. **Are request/response captures sufficient, or is live monitoring required?**
   Recommendation: bounded snapshots and explicit refresh for the first release;
   defer subscriptions until a concrete Grok Bot workflow requires them.
6. **Which candidate machines are initially approved, and may an unavailable
   machine be woken or started automatically?** Recommendation: use explicit
   per-host enrollment, initially test with `mac-studio` and `omarchy-dev-2` if
   James approves, then expand. Report unavailable machines without waking,
   starting or silently routing elsewhere. Candidate inventory is not approval.
