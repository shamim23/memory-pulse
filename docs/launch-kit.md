# Memory Pulse launch kit

## Positioning

**Memory Pulse is a private, floating memory monitor for AI-heavy Macs.** It groups browsers, AI agents, and development tools, warns only about sustained pressure, and helps people review what to close without killing anything automatically.

Avoid promising measured time savings or claiming that high RAM usage is inherently bad. Demonstrate pressure, workload identification, and safe user action.

## Demo storyboard

The included `assets/Memory-Pulse-Demo.mp4` is a 20-second product tour using real application views and real metrics:

1. 0–5 seconds: compact floating widget and product promise.
2. 5–10 seconds: expanded overview, workload groups, pressure, RAM, and swap.
3. 10–15 seconds: Focus Session review list; nothing is closed automatically.
4. 15–20 seconds: privacy and no-server differentiators.

For a live launch recording, use a controlled test workload rather than your personal desktop. Open a browser workload and an idle development task, show pressure change, then close only workloads that are safe to stop. Do not expose process arguments, API keys, private project names, notifications, or personal files.

## Show HN draft

**Title:** Show HN: Memory Pulse – a private floating memory monitor for AI-heavy Macs

**Text:**

I built Memory Pulse after my 8 GB Mac became slow while running browser tabs, AI agent CLIs, and development tools. Activity Monitor had the raw processes, but I wanted a small floating view that combined related helpers and answered a simpler question: what should I review first?

It is native SwiftUI/AppKit, supports Apple Silicon and Intel, and needs no account, analytics, Python runtime, or local server. It groups browsers and AI tools, shows macOS pressure and swap, and alerts only after pressure stays elevated for 45 seconds.

Focus Sessions let me mark the tools I am actively using and copy a review list of unrelated workloads. It deliberately never kills processes automatically. Pressure episodes stay in a local JSON file that can be cleared from the app.

Repository: https://github.com/shamim23/memory-pulse

The current release is ad-hoc signed rather than Apple notarized. RSS is approximate because shared pages can be counted more than once. I would especially value feedback from people running AI tools on 8–16 GB Macs: did it help you identify a safe action, and would you keep it running?

## Mac community post draft

**Title:** I made a private floating memory monitor for Macs running AI agents and lots of tabs

Memory Pulse is a free, open-source macOS app for understanding memory pressure without living in Activity Monitor. It combines Chrome/Safari helpers, Claude/Kimi/Codex and other tools into workload groups, tracks pressure and swap, and has a Focus Session view for deciding what to review before a coding session or meeting.

It is local-only, has no tracking, and never closes anything automatically. The DMG and source are at https://github.com/shamim23/memory-pulse. It runs on macOS 13+, with Apple Silicon and Intel support.

Current limitation: releases are ad-hoc signed, so macOS may require right-click → Open. I am looking for honest feedback on usefulness and notification fatigue, not just downloads.

## Beta outreach message

I’m testing Memory Pulse with people who regularly use a browser plus AI or development tools on an 8–16 GB Mac. It is a local-only floating monitor that helps identify workloads to review when pressure stays high. Would you try it for a week and tell me whether it helped you take a safe action, produced too many alerts, or stayed running?

Download: https://github.com/shamim23/memory-pulse/releases/latest

Feedback: https://github.com/shamim23/memory-pulse/issues/new?template=beta-feedback.yml

## Ten-person beta checklist

Recruit people with the target workload rather than ten random downloads. Ask each person for:

- Mac model and RAM
- Browser, AI, and development tools used
- Whether a pressure warning led to a safe action
- Whether any alert felt unnecessary
- Whether Focus Sessions were understandable
- Whether the app remained running after seven days
- CPU or memory overhead noticed from Memory Pulse itself

Track responses in GitHub Issues using the beta-feedback template. Do not add analytics solely to answer these questions.

## Launch sequence

1. Publish source, screenshots, universal DMG, and Homebrew tap.
2. Ask ten target users for feedback and fix correctness or notification problems first.
3. Add Developer ID signing and notarization when credentials are available.
4. Post the demo to one relevant community at a time; respond to technical questions and avoid repeated promotion.
5. Measure retained users and useful actions before expanding the launch.

Third-party submissions require the account owner's review and must follow each community's self-promotion rules.
