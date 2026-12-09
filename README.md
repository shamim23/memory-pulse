<p align="center">
  <img src="assets/icon.png" width="112" alt="Memory Pulse icon">
</p>

# Memory Pulse

**A private, floating memory monitor for AI-heavy Macs.** Know what to review before browser tabs, AI agents, and development tools make your Mac feel slow.

[Download the latest release](https://github.com/shamim23/memory-pulse/releases/latest) · [Watch the 20-second product tour](assets/Memory-Pulse-Demo.mp4)

![Memory Pulse overview](assets/overview.png)

## Why Memory Pulse?

Activity Monitor shows processes. Memory Pulse combines related workloads and puts the useful signals in a small always-available window:

- Native macOS memory pressure, RAM, compressed memory, and swap
- Browser helpers grouped with their browser
- Claude Code, Kimi Code, Codex CLI, and other AI tools grouped by product
- Searchable resident-memory process list
- Sustained-pressure alerts after 45 seconds, rather than noisy warnings for brief spikes
- A rolling 60-minute memory chart
- No account, analytics, tracking, Python runtime, or local web server

## Focus Sessions

Choose the apps that belong in your current coding session, meeting, or focused task. Memory Pulse shows unrelated workloads and their approximate resident memory, with a copyable review list.

![Focus Session](assets/focus.png)

Memory Pulse **never kills processes or closes apps automatically**. You decide what is safe to stop.

## Local Work Patterns

Warning and critical pressure episodes are recorded locally with their duration, peak RAM usage, and largest workload groups. Use Patterns to see repeated pressure over the last seven days or clear the history.

History is stored at:

```text
~/Library/Application Support/Memory Pulse/pressure-episodes.json
```

Nothing is uploaded.

## Install

Requires **macOS 13 or later**. Release builds contain both **Apple Silicon and Intel** executables.

### Homebrew

```bash
brew install --cask shamim23/memory-pulse/memory-pulse
```

Homebrew 7 and later may ask you to review and trust this third-party tap. After reviewing [the cask](https://github.com/shamim23/homebrew-memory-pulse/blob/main/Casks/memory-pulse.rb), run `brew trust shamim23/memory-pulse`, then repeat the install command.

### DMG

1. Download `Memory.Pulse.dmg` from the [latest release](https://github.com/shamim23/memory-pulse/releases/latest).
2. Open the DMG and drag Memory Pulse to Applications.
3. Launch Memory Pulse from Launchpad or Applications.

Releases are currently ad-hoc signed and are **not Apple notarized**. macOS may ask you to right-click the app and choose **Open**. Only install software you trust.

## Build from source

Install Apple's Command Line Tools, then run:

```bash
git clone https://github.com/shamim23/memory-pulse.git
cd memory-pulse/macos
./build.sh
open "build/Memory Pulse.app"
```

The build creates a universal app with an ad-hoc signature. Full Xcode is not required.

## Optional web dashboard

The original dependency-free web version is included:

```bash
python3 app.py --open
```

It listens only on `127.0.0.1`. The native app does not use it.

## Understanding the numbers

- Memory pressure comes from macOS and is generally more useful than RAM usage alone.
- RAM in use is calculated from active, wired, and compressed pages.
- Process memory is resident memory (RSS). Shared pages can appear in multiple processes, so groups are approximate and are not guaranteed reclaimable memory.
- Swap is slower than RAM. Persistently high swap after closing workloads may be cleared by restarting.
- A Focus Session's review total is a guide, not a promise of memory you will recover.

## Feedback

Use [GitHub Issues](https://github.com/shamim23/memory-pulse/issues) for bugs and feature ideas. Beta testers can use the **Beta feedback** issue template.

Useful feedback includes your Mac model, total RAM, typical tools, whether a warning led to a safe action, and whether you kept Memory Pulse running after a week.

## License

[MIT](LICENSE)
