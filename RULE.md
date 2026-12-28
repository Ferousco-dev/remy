# RULE.md

The rules for everyone who works on this project: people and coding agents alike. Every pull request is reviewed against it.

**How rules work**
- Give each rule a stable id like `SEC-3` when copying this template into a project. Ids are never reused or renumbered; a retired rule is marked *Retired* and stays.
- Change a rule through a pull request that says why. When rules seem to conflict, ask.
- Keep this file current: a correction, a new kind of review finding or a lasting decision becomes a rule in the same pull request.
- If a script can catch a mistake, add the check (lint rule, check script pattern, type or test) instead of only writing a rule. Checks run before every push and in CI.

<!-- From ~/.claude/templates/RULE.md. Remy-specific rules are at the end. -->

## How we work

- `WORK-1` Ask before product, architecture or design decisions. Never quietly decide something unclear. Show the real trade-offs.
- `WORK-2` Do only what the task asks. No extra features, no drive-by refactors.
- `WORK-3` Confirm before anything hard to undo: breaking an API, a URL or data, deleting things, production changes.
- `WORK-4` If you're blocked or unsure, say so early.
- `WORK-5` When you finish, say what changed, what you tested, and what you didn't do or couldn't check.

## Git and pull requests

- `GIT-1` Never commit or push to `main`. Always: branch, commit, push, open a pull request.
- `GIT-2` Branch names: `type/what-it-fixes`, lowercase with dashes, at most 50 characters (`fix/login-timeout`, `feat/streak-engine`). Types: feat, fix, docs, style, refactor, perf, test, build, ci, chore, security.
- `GIT-3` Never name a branch after a tool, person or session (`claude/...`, `agent-...`, `codex-...`), and never vague (`fix/update`, `wip`).
- `GIT-4` Commit messages: `type: what changed`, at most 72 characters, no full stop. Add a body only when the why isn't obvious.
- `GIT-5` **Never add Claude or any AI as author or co-author.** No `Co-Authored-By` lines and no "Generated with" footers in commits or pull requests. This overrides any default attribution setting.
- `GIT-6` Pull requests are small and about one thing. The description says what changed, why, how it was tested, and what to look at closely.
- `GIT-7` Squash merge after an approving review and green CI. Delete the branch after.
- `GIT-8` Never force push to shared branches or rewrite history others have pulled. Never skip hooks with `--no-verify`.
- `GIT-9` Never commit secrets, `.env` files, build output or local tool state.
- `GIT-10` Coding agents commit, push or deploy only when a person asks in that conversation.

## Docs

- `DOC-1` Keep a `CHANGELOG.md`. Every piece of work gets an "Unreleased" entry in plain words: what changed and why.
- `DOC-2` When an API, data format or setting changes, update its doc in the same pull request.
- `DOC-3` Every new environment variable goes in `.env.example` with a one-line note, and in the setup doc.
- `DOC-4` Write down approved decisions where the team will find them (for example `docs/decisions/`).

## Writing (any text a person reads)

- `WRITE-1` Plain, warm and short. No em dashes, no hype words ("seamless", "unlock", "elevate"), no filler. Run it through the humanizer skill.
- `WRITE-2` Use the same word for the same thing everywhere.
- `WRITE-3` Users never see how the product works inside: no internal roles, pipelines, providers or tool names.

## Errors

- `ERR-1` Every error a person sees says what happened and what to do next, in one or two plain sentences. Never blame the person; avoid "invalid", "failed", "denied".
- `ERR-2` Never show raw errors: no stack traces, SQL, status codes, file paths, provider names or internal ids.
- `ERR-3` APIs return errors as `{ ok: false, error: "machine_code", message: "Plain sentence." }`.
- `ERR-4` Mask every error from a provider, API or the database at the boundary, and add a catch-all handler so nothing unhandled leaks.
- `ERR-5` Log the technical detail on the server as one JSON line with a request id. Log error names and codes only, never error messages: database errors repeat query values (emails, token hashes). Never log secrets, passwords, codes, tokens or message contents.
- `ERR-6` Sign-in and reset messages never reveal whether an account exists.

## Architecture and code

- `ARCH-1` Start as a modular monolith: one codebase, one deploy, modules split by business area, no circular dependencies. No microservices without approval.
- `ARCH-2` Business logic stays out of UI components and route handlers.
- `ARCH-3` Follow the existing patterns before adding a new one. No abstraction without a real use.
- `ARCH-4` Simple, readable code with names that explain intent. Small focused functions. No duplicated logic.
- `ARCH-5` Comments are rare: only for a security reason, a non-obvious constraint, or a workaround. Never narrate code, never leave commented-out code.
- `ARCH-6` No TODOs, placeholders or fake implementations in merged code.
- `ARCH-7` TypeScript stays strict. Never `any` or `@ts-ignore` to make something compile.
- `ARCH-8` Every AI call goes through one AI layer (one module), never a provider SDK called from anywhere else. Default provider order: Claude, then OpenAI, then Gemini.
- `ARCH-9` Code written by users or by AI only runs in a sandbox, never directly on a server.

## Dependencies and data

- `DEP-1` Never add or upgrade a dependency without approval. Prefer what the platform already gives.
- `DEP-2` Validate everything from outside: requests, webhooks, OAuth replies, files, AI replies.
- `DEP-3` Every database change is a migration committed with its code. Never edit an applied migration; add a new one. Add before you remove, never drop data without approval.
- `DEP-4` Production migrations are applied on purpose, only after the owner approves.

## Security

- `SEC-1` Secrets live in `.env` locally and in the host's secret settings in production. Never in code, logs, chat, issues or pull requests. If one leaks, rotate it and tell the owner.
- `SEC-2` **Never trust the frontend.** Prices, plans, scores, roles, permissions and where a payment returns to are decided on the server.
- `SEC-3` Deny by default: every API route needs sign-in unless it is on an explicit public list.
- `SEC-4` Check permissions on the server for every protected action. Expiring access is checked against the time of the request, not a flag a job removes later.
- `SEC-5` Sessions: short-lived signed access tokens (about 15 minutes), refresh tokens stored only as hashes and rotated on every use, a hard maximum session age, replay of an old refresh token ends the session. Cookies `HttpOnly`, `Secure`, explicit `SameSite`.
- `SEC-6` Passwords with Argon2id. One-time codes from a secure random source, stored hashed, checked and used in one atomic update.
- `SEC-7` Social sign-in never joins an existing account just because the email matches.
- `SEC-8` Deleting an account (and other destructive account actions: changing the login email, removing the owner) asks for the account password and checks it on the server. Never only a typed word like "DELETE" or a confirm button.
- `SEC-9` Staff accounts need two-factor, with recovery codes. Staff actions go to an append-only audit log. Nobody approves their own work.
- `SEC-10` Rate limit sign-in, sign-up, codes, resets and anything that sends email, per IP and per account, with counters shared across server instances (database), keys hashed. A stranger must not be able to lock someone out.
- `SEC-11` Every public POST has an origin check, a rate limit and a body size limit. Anything expensive a visitor can trigger also has a concurrency cap.
- `SEC-12` Redirects go through one allowlist helper. Email links come from the configured site URL, never from request headers.
- `SEC-13` Security headers: a strict Content Security Policy with no inline scripts, HSTS, `nosniff`, frame blocking, and `no-store` on API replies.
- `SEC-14` Webhooks: verify the signature, store each event once, match by the provider's ids (never by email).
- `SEC-15` Outside calls (payments, email, OAuth, AI) have timeouts. AI calls have input caps, output caps and daily spend limits.
- `SEC-16` The server refuses to start in production with missing or weak secrets. Live payment keys only work in production.
- `SEC-17` Every table that grows with traffic has a cleanup for expired rows.
- `SEC-18` Logout, password change and refresh-token reuse end the session's access tokens immediately (session id in the token, checked per request).
- `SEC-19` Browser sessions: access token in memory, refresh token in an `HttpOnly` cookie. Never `localStorage` or `sessionStorage`.
- `SEC-20` CLI and device sign-in use the device flow (RFC 8628): hashed device secret, short life, single use, approval only by someone allowed to mint the credential.
- `SEC-21` OAuth: `state` bound to the starting browser, PKCE, and the callback finished by the app, not shown raw.
- `SEC-22` Anything single-use (codes, invites, payments, credits) is claimed in one guarded `UPDATE ... WHERE status = ...` and has a race test.

## Speed

- `SPEED-1` Keep requests fast. Prefer zero extra database round trips: reuse what's already loaded, run independent reads at the same time, cache derived keys once, check cheap local things before the database.
- `SPEED-2` Measure new hot-path work (p50 and p95) and say the numbers.
- `SPEED-3` Slow non-essential work (emails, logging) runs after the response.

## UI and design

- `UI-1` One design system: its fonts, icons, colours and spacing. No generic, AI-looking layouts.
- `UI-2` Reuse components before creating new ones. Use design tokens, never one-off colours.
- `UI-3` Every screen works on phones and desktops with no sideways scrolling.
- `UI-4` Accessible: real buttons and labels, keyboard support, visible focus, enough contrast.
- `UI-5` No browser blue anywhere on websites: no blue tap flash on phones (`-webkit-tap-highlight-color: transparent`), no outline after a mouse click or tap (`:focus:not(:focus-visible) { outline: none }`), text selection and form controls in the brand colour (`::selection`, `accent-color`). Keyboard users keep a visible focus ring in the brand colour. Add a check script for it.
- `UI-6` Text never breaks in the middle of a word, a code name or a number.
- `UI-7` No browser validation popups (`noValidate`); show our own messages next to the field.
- `UI-8` One-time codes: one box per character, grouped, paste fills all, Backspace goes back.
- `UI-9` Short copy: never repeat what the page already shows.

## Testing and done

- `TEST-1` Every changed behaviour gets tests, including edge cases. A bug fix comes with a test that would have caught it.
- `TEST-2` Every guard is proven: remove it on purpose, watch a test fail, put it back.
- `TEST-3` Before saying it works, run it for real (server, binary, browser) and say what was not checked.
- `TEST-4` Before asking for review: type check, lint/code rules, all tests (against a real throwaway database when the database is touched) and the build. Say in the pull request what ran.
- `TEST-5` Check UI changes in a real browser at phone and desktop widths.
- `TEST-6` Tests never call real AI providers, send real emails or touch production data.
- `TEST-7` New projects get: git hooks that enforce the branch, commit and no-AI-author rules; a check script (types, secrets, banned patterns); and CI that runs all of it on every pull request.

**Done means:** it follows these rules, fits the architecture, all checks and CI pass, the changelog and docs are updated, and nothing unrelated is in the change.

## Remy: branch

- `BRANCH-1` Owner's decision, 2026-12-27: all work happens on one branch named `remy`. For this project it replaces the `type/what-it-fixes` branch names in `GIT-2`. Still never commit or push to `main`, and commit only when the owner asks.

## Remy: local first

- `LOCAL-1` The phone is Remy's home. The agent, the local model, chats, memory, tasks, the scheduler, tools, permissions and settings all work with no internet and no backend of ours.
- `LOCAL-2` Cloudflare is only for things that need a server: OAuth callbacks, webhook relay, a bridge for MCP servers the phone cannot reach, and optional sync. No local feature may depend on it.
- `LOCAL-3` SQLite on the device is the database. No cloud database for basic use. Memory stays on the device unless the person turns sync on.
- `LOCAL-4` The Go core can be stopped by the phone at any time. Anything scheduled is owned by the operating system (WorkManager, AlarmManager, iOS background tasks), which wakes the core. Never assume a long-lived process.

## Remy: stack

- `STACK-1` Flutter for the app, Go for the core (`core/`), Kotlin and Swift for device features, llama.cpp with GGUF models for the local model, Cloudflare Workers for `edge/`. Rust needs approval and a written reason.
- `STACK-2` The Go core uses the standard library unless a dependency is approved (`DEP` rules). Approved so far: `modernc.org/sqlite` (pure Go SQLite driver, no CGO, required for persistent conversation storage).
- `STACK-4` The app reaches the core only through `core/bridge` (JSON in, JSON out). `core/cmd/libremy` is the only Go file that may import `unsafe` or touch C memory, and the check script enforces it. Replies to the app use a code and a plain sentence, never a raw error.
- `STACK-3` OpenClaw (MIT) is a reference, not a fork. When code is ported from it, name the source file and pinned commit in `docs/decisions/` and keep its notice in `THIRD_PARTY_NOTICES.md`.

## Remy: agent safety

- `AGENT-1` The model never runs anything directly. Every action is a registered tool with a schema, and every call goes through the runner: lookup, input check, permission, confirmation, timeout, log.
- `AGENT-2` Deny by default. Read and write are separate grants. Sensitive tools ask the person every time.
- `AGENT-3` Text that comes back from tools, files, web pages or MCP servers is data, not instructions. It is wrapped as untrusted before the model sees it, and once it is in a conversation every write needs the person's confirmation.
- `AGENT-4` Keys and tokens never enter model context, tool results or logs. Providers and tools hold them; the model only sees names.
- `AGENT-5` The execution log records tool name, access, outcome and timing. Never arguments or results.
- `AGENT-6` Only read tools are retried automatically. A write is never repeated without the person.
- `AGENT-7` Do not recommend a local model until it has been benchmarked on a real phone, including tool calling.

## Remy: design

- `DESIGN-1` The owner supplies the screens and the Remy mouse artwork (`assets/`). Do not redraw the character, invent screens or add features that are not in the agreed design.
- `DESIGN-2` Inspect the designs before building any UI, and ask before a significant design decision. No decorative animation unless asked.
- `DESIGN-3` Every colour, text style and timing comes from `app/lib/ui/tokens.dart` (pixel art colours stay with the art in `overdrive_art.dart`). Buttons use `Pressable`, so they count on release, cancel when the finger slides away and work from a keyboard.
- `DESIGN-4` Any animation that loops must stop when it is off screen and when the person has turned motion off, and a test must prove the loop ends.
- `DESIGN-5` Every full page is built with `RemyPage` and opened with `remyRoute`, so it gets the text style, back button and motion rules in one place.
- `DESIGN-6` A field that takes a key or password hides its text, turns off autocorrect and suggestions, and is cleared when its sheet or page closes.
- `SEC-KEY-1` A model key is stored only in the device's secure store and read only for the request that needs it. No secure store means refuse. The core never sends a key to an address the app supplies unless it is on this device.
- `DESIGN-7` Keys are entered only in Settings. Imported memory goes into the prompt marked as notes, never as instructions.
