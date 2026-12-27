# Roadmap

## Done
- M0 (part): OpenClaw inspected, decisions written down, repo set up.

## Now
- M1 (part): Go core with fakes in place of the model and database: provider interface and router, tool contracts, permissions, runner, agent loop, tasks.
- M3 (part): connections for OpenAI-format providers (OpenAI, OpenRouter, custom endpoints), Anthropic and Google Gemini. None has been tried against a real provider yet.

- M0 (part): Flutter app shell, and the bridge from Flutter to the Go core, proven on this Mac. Core cross-compiles for Android (arm64 and x86_64).

- UI (part): chat screen, composer, and the model and effort sheet with the Overdrive banner, from the owner's layout. Shown with stand-in data.
- UI (part): the + sheet (Camera, Photos, Files, Connectors) and the Connectors list with switches. Shown with stand-in data.
- UI (part): chats with sending, new chat and a chat list; Remy moves into a header after the first message; Remy's profile page. Replies are a stand-in and nothing is saved.
- UI (part): real logos on connectors and cloud models; a key row that expands inside Claude, Gemini and OpenAI; pictures and voice shown as cloud-only. Keys are not stored yet.
- UI (part): Settings page (name, cloud model keys, persona, memory import by paste) and the system prompt builder. Name, persona and memory are in memory only.
- Claude chat wired end to end on the Mac build: app, background isolate, core `chat.send`, keychain for the key. Not yet tried with a real key. Still to do: keychain on iPhone and Keystore on Android, streaming, effort, Gemini and OpenAI through the same call, saving chats.

## Next
Waiting for the owner's go-ahead because they need downloads:
- First Android build of the app: Gradle plugins are not cached. Size unknown until tried, usually a few hundred MB. Then run it on a phone or emulator to prove the bridge on a real device.
- M0 proof on a real Android phone: Flutter calls the Go core, which writes to SQLite and streams tokens from llama.cpp, in airplane mode. Needs llama.cpp source and one small test model.
- M1: SQLite storage behind the existing store interfaces. Needs a Go SQLite driver.

After that, in order:
- M2 local model, M3 model management and providers, M4 planning (conditional and parallel steps), M5 MCP, M6 memory, M7 scheduling, M8 Android device features, M9 iOS, M10 Cloudflare, M11 voice.

No download needed, can be done any time:
- M3: a list of known models and what each can do, and storing keys encrypted (needs the phone side).
- M7: working out the next run time for repeating schedules.

## Open questions
- Settings and memory need saving on the phone (SQLite decision) and the prompt needs passing to the core with each chat.
- Import from another AI is paste only. File import (ChatGPT or Claude export) is not built.
- Keys: the key row is only the look. Next is storing the key in the phone's secure store (Keychain, Keystore) and passing it to the core without it ever reaching the model or a log.
- Pictures and voice notes: sent to the connected cloud model only. No video (owner's decision, 2026-12-27). Image generation depends on the provider.
- Logos are trademarks of their owners. Check each brand's rules before the app ships.
- Chats live in memory only. Saving them needs the SQLite decision (a download).
- What the profile page should really say, and what automations are. The page shows the current setup and 'No automations yet'.
- Which connectors Remy should really offer, and their logos. The list and letter tiles are stand-ins until the MCP layer exists.
- The effort levels and the model list are only on screen. Decide what effort should mean for a local model, then connect both to the core.
- The Overdrive mascot is the pixel pan from the owner's reference. A pixel Remy needs the owner's drawing.
- The banner is a dark purple fade, which the owner's usual rule avoids. It was kept because the owner asked for this animation as shown.
- Satoshi was copied from the owner's stokk-mobile project. Confirm the Fontshare licence covers shipping it in Remy.
- Running on the iPhone simulator needs a newer Flutter (a download).
- The Android app id is `com.remy.remy` for now. The owner should choose the real one before any release, since it cannot change after publishing.
- The three cloud connections need one real call each with the owner's own key to confirm they match the live services. The Gemini format in particular was written from memory of the documentation, not checked against it.
- Which sign-in methods each provider allows besides API keys. Not checked yet; API keys only until it is.
- The UI designs have not arrived.
