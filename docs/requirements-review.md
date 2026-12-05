# Requirements review

Adversarial self-review of the revised draft, 2026-12-05. This reviews the
requirements, not implementation correctness or deployment security.

| Challenge | Resolution |
| --- | --- |
| Can an unfamiliar contributor understand the project without private context? | Removed personal names, machine inventories, private-note references and session history from all current project documents. Requirements use public sources. |
| Does “minimal passthrough” accidentally allow writes? | R4 requires only supported read operations. A generic unrestricted Rex call would violate V1 scope. No extra approval framework is required. |
| Does host discovery create duplicate configuration? | R2 uses Rex's configured remotes and the local server; no gateway host registry. |
| Are controls for a future write feature burdening V1? | Removed mutation journals, deduplication, control opt-ins and custom identity/snapshot machinery. Kept explicit targeting, finite work and honest errors. |
| Does read-only imply confidentiality? | The draft explicitly states that admitted clients can read terminal secrets. No per-session restriction or unreliable automatic redaction is assumed. |
| Is “streamable” confused with live agent monitoring? | Compared captures, polling and live updates; client support and background scheduling are separate requirements. |
| Does a public repository already make this licensed open-source software? | README states license selection is pending. Select a license before releasing code; none was chosen on the owner's behalf. |

The requirements now have 13 entries instead of 39. Each describes necessary
V1 behavior or a small operational safeguard; detailed schemas, numeric limits
and dependency selection remain design work. Monitoring scope remains open.

Historical commits still contain the previous documents. Updating current files
does not erase earlier public content; no history rewrite was performed.
