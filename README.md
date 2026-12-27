<p align="center">
  <img src="docs/remy-circle.png" alt="Remy, a small mouse in a brown jumper" width="180">
</p>

<p align="center">
  <img alt="Go 1.27" src="https://img.shields.io/badge/Go-1.27-00ADD8?logo=go&logoColor=white">
  <img alt="Flutter 3.38" src="https://img.shields.io/badge/Flutter-3.38-02569B?logo=flutter&logoColor=white">
  <img alt="Dart 3.10" src="https://img.shields.io/badge/Dart-3.10-0175C2?logo=dart&logoColor=white">
  <img alt="Android and iOS" src="https://img.shields.io/badge/Android_%2B_iOS-in_progress-8B4A1E">
  <img alt="No third-party packages" src="https://img.shields.io/badge/third--party_packages-0-284A8C">
</p>

<p align="center"><b>A personal AI agent that lives on your phone.</b></p>

Remy runs on your phone first. Your chats and memory stay on the device, a local model does the thinking, and cloud models (Claude, Gemini, OpenAI) are there only if you turn them on. Every action Remy takes goes through a permission check before it runs.

<p align="center">
  <img src="docs/screens/chat.png" alt="Chat screen" width="240">
  <img src="docs/screens/models.png" alt="Model sheet" width="240">
  <img src="docs/screens/overdrive.png" alt="Effort sheet with the Overdrive banner" width="240">
</p>

## Where things stand

| Part | Where | State |
|---|---|---|
| Agent core | `core/` (Go) | Tools, permissions, the runner, the agent loop and tasks are built and tested with fake models |
| Cloud connections | `core/provider/` | OpenAI format, Claude and Gemini over plain HTTPS. Not yet tried against the real services |
| App | `app/` (Flutter) | Chats, Remy's profile, the model and effort sheet, and the + sheet with connectors. Claude answers through the core with your own key on the Mac build; the rest is stand-in data |
| Local model, memory, MCP | not started | Planned: llama.cpp, SQLite and the official MCP protocol |
| Edge | `edge/` | Not started. Cloudflare Workers, for outside connections only |

The app has not run on a phone yet. The full plan is in **[docs/ROADMAP.md](docs/ROADMAP.md)**.

## Quick start

```bash
git config core.hooksPath git-hooks
scripts/build-core.sh host
scripts/check.sh
```

The first line turns on the git hooks, so don't skip it. Nothing here downloads anything: the core uses only the Go standard library and the app uses no pub packages.

## Scripts

| Command | What it does |
|---|---|
| `scripts/check.sh` | Format, vet, tests with the race detector, and banned patterns (runs before every push) |
| `scripts/build-core.sh host` | Builds the core as a library for this Mac, which the app tests need |
| `scripts/build-core.sh android` | Builds the core for Android phones |
| `cd core && go test ./...` | Core tests only |
| `cd app && flutter test` | App tests only (build the core first) |

## How it's built

A **Go** core does the agent work and a **Flutter** app shows it. The app reaches the core through one door, `core/bridge`: JSON in, JSON out.

```text
core/
├── llm/          messages, the provider interface, the model router
├── provider/     cloud connections and their shared safety rules
├── tool/         tool contracts and input checking
├── permission/   grants, with read and write kept apart
├── runner/       the only path a tool call can take
├── agent/        the loop that talks to a model and calls tools
├── task/         multi-step tasks with checkpoints, resume and cancel
└── bridge/       the door between app and core
app/
└── lib/
    ├── core/     calls into the Go core
    └── ui/       chat screen, model and effort sheet, Overdrive banner
```

A model can never run a tool by itself. Each call is looked up, checked against your grants, validated, confirmed if it writes, timed and logged. Anything not allowed is refused.

## Contributing

1. Read **[RULE.md](RULE.md)**.
2. Work on the `remy` branch. There is no `main`.
3. Commit short and sharp: `fix: stop the sheet closing on a nudge`.
4. Run `scripts/check.sh` before you push. The hooks run it for you too.

## Docs

| | |
|---|---|
| [RULE.md](RULE.md) | The project rules (start here) |
| [CHANGELOG.md](CHANGELOG.md) | What changed |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Done, now, next |
| [docs/decisions/0001-foundation.md](docs/decisions/0001-foundation.md) | The decisions the project is built on |
