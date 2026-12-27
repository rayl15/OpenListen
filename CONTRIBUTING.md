# Contributing to OpenListen

Thanks for helping. Please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Issues and pull requests are
welcome, especially:

- Bee **Frontier** and **Pioneer** reports: firmware version and `beekit info` output (it holds no key).
- New connectors (or MCP servers worth supporting) and better prompts or recipes for the assistant.
- On-device measurements: battery, reconnects, transcription and model latency, memory.

## Before you open an issue

**Never attach** Bluetooth traces (`.pklg`, `.btsnoop`), sysdiagnose archives, recordings, the app's
database, `secrets.json` or screenshots of your key. They contain your conversations, your email and
your Bee's audio key. Describe what happened and paste the relevant lines from the app's event log
(Settings → Troubleshooting → Event log) after reading them yourself.

## Building and testing

See [`App/README.md`](App/README.md) for the app and [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for how
the pieces fit. The tests that need no hardware:

```bash
cd App/BeeKit && swift test                      # protocol, capture, pipeline
cd Packages/OpenListenKit && swift test          # models, memory, agent, connectors
cd tools/beekit && uv run pytest                 # Mac CLI
```

Tests that run a real model are opt-in (see `OPENLISTEN_APPLE_MODEL` and `OPENLISTEN_MLX_MODEL` in the
test sources). Building a target that uses MLX from the command line needs
`-skipMacroValidation -skipPackagePluginValidation`.

Keep your signing team, bundle ID and Google client ID in a personal `*.local.sh` script (git-ignored),
not in the project file.

## Pull requests

- One change per PR, with tests for logic that doesn't need hardware.
- Say what you verified on a device, and on which Bee and iOS version.
- Code is MIT. Model weights are never committed: the app downloads them, pinned and checksummed.

## What happens to your PR

- **CI** (GitHub Actions) runs the BeeKit and OpenListenKit tests, the `beekit` CLI tests, and an unsigned
  simulator build of the app (one macOS job and one Linux job). Both must pass before merging. Live-model tests don't run in CI.
- **CodeRabbit** reviews every PR automatically. Treat its comments as suggestions; reply to it in the PR
  to ask why or to push back. A maintainer still reviews and merges.
- Conversations on the PR must be resolved before it can merge.
