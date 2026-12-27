# 0001 Foundation decisions

Approved by the owner on 2026-12-27.

## 1. OpenClaw is a reference, not a fork
OpenClaw (MIT, OpenClaw Foundation) is a TypeScript app that runs on Node around a Gateway server. Its phone apps are companions that pair with that Gateway and hold no agent, memory or scheduler. Our core is Go and lives on the phone, so its code cannot be imported.

We port ideas and small pieces, and name the source each time:

| Area | OpenClaw source | What we do |
|---|---|---|
| Android device features | `apps/android` handlers (calendar, contacts, notifications, device, location, photos, system) | Adapt the Kotlin |
| Repairing tool calls from weak models | `packages/tool-call-repair`, llama.cpp grammar cleaning in `packages/ai` | Port to Go |
| Agent loop, repeat guards, compaction | `packages/agent-core` | Port the design |
| Wrapping outside text as untrusted | `src/security/external-content.ts`, `agent-core/turn-taint.ts` | Port the design (done in `core/runner`, `core/agent`) |
| Providers | `packages/ai` | Design only |
| MCP client | `src/agents/mcp-*` | Replace with the official Go MCP SDK |
| Memory | `extensions/memory-core` | Design only, on SQLite full-text search first |
| Scheduling | `src/cron` | Replace: it assumes a server that is always on |
| Gateway, channels, pairing | most of the repo | Not needed |

The repo is about 24 GB with history. Read it through the GitHub API. A reference commit will be pinned when the first code is ported.

## 2. The Go core is a library inside the app
The core is built as a shared library and called from Flutter over FFI. llama.cpp is linked into the same library, not run as a separate server as OpenClaw does. Kotlin and Swift call into the same library for background work.

Why: one process, no local network port to protect, and it works on iOS, where starting another process is not allowed.

## 3. The operating system owns scheduling
The phone can stop the core at any time. Schedules are stored in SQLite and registered with WorkManager or AlarmManager on Android and background tasks on iOS. When one fires, the system wakes the core, which runs the task and saves a checkpoint.

## 4. Cloudflare only does what needs a server
OAuth callbacks, webhook relay, a bridge for MCP servers the phone cannot reach, and optional sync. It keeps as little as it can. If it is down, only new sign-ins and incoming webhooks pause.

## 5. Dependencies wait for approval and for data
The core uses only Go's standard library for now. A Go SQLite driver, the official Go MCP SDK (Apache-2.0), llama.cpp (MIT) and a test model all need a download, so they wait for the owner's go-ahead with the size stated first.

## 6. Provider sign-in
API keys only until each provider's rules for other sign-in methods are checked (M3). A Claude subscription is not assumed to work for third-party API calls.

## 7. Cloud connections use plain HTTPS, not SDKs
Decided by the owner on 2026-12-27. Anthropic and Google both publish Go SDKs, and Anthropic recommends theirs. Neither was on the machine, and both bring large dependency trees (AWS, Google Cloud, gRPC, OpenTelemetry) for what Remy needs: one streaming call each. The connections are written against the HTTP APIs with only Go's standard library, behind the `llm.Provider` interface, so an SDK can replace one later without touching anything else. The cost: if a provider changes its format, we find out when a call fails.

Not used from Anthropic's defaults, on purpose for now: server-side refusal fallbacks (a beta that changes which model answers and what is billed), an explicit effort level, and showing reasoning summaries. These are product choices for M3.

## Not checked
- OpenClaw was read through folder listings, readmes and manifests, not every source file.
- No model has been benchmarked. No phone build has been made.
