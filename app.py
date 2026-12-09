#!/usr/bin/env python3
"""Memory Pulse: a local-only macOS memory dashboard using the standard library."""

import argparse
import json
import os
import platform
import re
import subprocess
import sys
import threading
import time
import webbrowser
from collections import defaultdict, deque
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

BASE_DIR = Path(__file__).resolve().parent
STATIC_DIR = BASE_DIR / "static"
HISTORY_SIZE = 1200


def run_command(args, timeout=6):
    result = subprocess.run(
        args,
        check=True,
        capture_output=True,
        text=True,
        timeout=timeout,
    )
    return result.stdout


def sysctl_number(name):
    return int(run_command(["sysctl", "-n", name]).strip())


def parse_apple_size(value):
    match = re.fullmatch(r"([0-9.]+)([BKMGT]?)", value)
    if not match:
        return 0
    number, unit = match.groups()
    multipliers = {"": 1, "B": 1, "K": 1024, "M": 1024**2, "G": 1024**3, "T": 1024**4}
    return int(float(number) * multipliers[unit])


def read_memory():
    output = run_command(["vm_stat"])
    page_size_match = re.search(r"page size of (\d+) bytes", output)
    page_size = int(page_size_match.group(1)) if page_size_match else os.sysconf("SC_PAGE_SIZE")
    pages = {}
    for line in output.splitlines():
        match = re.match(r"^([^:]+):\s+([\d]+)\.?$", line)
        if match:
            pages[match.group(1).strip()] = int(match.group(2))

    total = sysctl_number("hw.memsize")
    active = pages.get("Pages active", 0)
    wired = pages.get("Pages wired down", 0)
    compressed = pages.get("Pages occupied by compressor", 0)
    used = min(total, (active + wired + compressed) * page_size)
    available = max(0, total - used)

    try:
        pressure_level = sysctl_number("kern.memorystatus_vm_pressure_level")
    except (OSError, ValueError, subprocess.SubprocessError):
        pressure_level = 0

    free_percent = round(available / total * 100) if total else 0
    try:
        pressure_output = run_command(["memory_pressure"])
        free_match = re.search(r"System-wide memory free percentage:\s*(\d+)%", pressure_output)
        if free_match:
            free_percent = int(free_match.group(1))
    except (OSError, subprocess.SubprocessError):
        pass

    swap = {"total": 0, "used": 0, "free": 0, "used_percent": 0}
    try:
        swap_output = run_command(["sysctl", "vm.swapusage"])
        for key in ("total", "used", "free"):
            match = re.search(rf"{key} = ([0-9.]+[BKMGT]?)", swap_output)
            if match:
                swap[key] = parse_apple_size(match.group(1))
        swap["used_percent"] = round(swap["used"] / swap["total"] * 100) if swap["total"] else 0
    except (OSError, subprocess.SubprocessError):
        pass

    pressure = {
        1: ("Normal", "normal"),
        2: ("Warning", "warning"),
        4: ("Critical", "critical"),
    }
    pressure_label, pressure_tone = pressure.get(pressure_level, ("Unknown", "unknown"))

    return {
        "total": total,
        "used": used,
        "available": available,
        "used_percent": round(used / total * 100, 1) if total else 0,
        "free_percent": free_percent,
        "compressed": compressed * page_size,
        "wired": wired * page_size,
        "active": active * page_size,
        "pressure_level": pressure_level,
        "pressure_label": pressure_label,
        "pressure_tone": pressure_tone,
        "swap": swap,
    }


BROWSERS = [
    ("Google Chrome", "Google Chrome"),
    ("Brave Browser", "Brave"),
    ("Microsoft Edge", "Microsoft Edge"),
    ("Firefox", "Firefox"),
    ("Safari", "Safari"),
    ("Arc.app", "Arc"),
    ("Chromium", "Chromium"),
    ("Vivaldi", "Vivaldi"),
    ("Orion", "Orion"),
    ("Zen.app", "Zen"),
]

AI_EXECUTABLES = {
    "claude": "Claude Code",
    "claude-code": "Claude Code",
    "kimi": "Kimi Code",
    "kimi-cli": "Kimi Code",
    "codex": "Codex CLI",
    "codex-cli": "Codex CLI",
    "gemini": "Gemini CLI",
    "aider": "Aider",
    "opencode": "OpenCode",
    "goose": "Goose",
    "amp": "Amp",
    "crush": "Crush",
    "qwen": "Qwen Code",
    "qwen-code": "Qwen Code",
    "copilot": "Copilot CLI",
}

AI_APPS = [
    ("Cursor.app", "Cursor"),
    ("ChatGPT.app", "ChatGPT"),
    ("Claude.app", "Claude"),
]

TERMINALS = [
    ("iTerm2", "iTerm"),
    ("Apple_Terminal", "Terminal"),
    ("Terminal.app", "Terminal"),
    ("Warp.app", "Warp"),
    ("WezTerm", "WezTerm"),
    ("Ghostty", "Ghostty"),
    ("Alacritty", "Alacritty"),
    ("kitty", "Kitty"),
]


def app_name(text):
    match = re.search(r"/([^/]+)\.app/", text)
    return match.group(1) if match else None


def classify_process(comm, args):
    args_executable = args.split(None, 1)[0] if args else comm
    executable = Path(args_executable).name.lower()
    haystack = f"{comm} {args}"
    lowered = haystack.lower()

    for needle, name in BROWSERS:
        if needle.lower() in lowered:
            return name, "browser"

    if executable in AI_EXECUTABLES:
        return AI_EXECUTABLES[executable], "ai"

    node_ai_packages = [
        ("@anthropic-ai/claude-code", "Claude Code"),
        ("@openai/codex", "Codex CLI"),
        ("@google/gemini-cli", "Gemini CLI"),
        ("@qwen-code/qwen-code", "Qwen Code"),
    ]
    for needle, name in node_ai_packages:
        if needle in lowered:
            return name, "ai"

    for needle, name in AI_APPS:
        if needle.lower() in lowered:
            return name, "ai"

    for needle, name in TERMINALS:
        if needle.lower() in lowered:
            return name, "terminal"

    if "jest-worker" in lowered:
        return "Jest workers", "development"
    if executable in {"node", "nodejs"}:
        return "Node.js", "development"
    if executable.startswith("python"):
        return "Python", "development"
    if "Visual Studio Code" in haystack or "Code Helper" in haystack:
        return "VS Code", "development"
    if "Docker.app" in haystack or "com.docker" in haystack:
        return "Docker", "development"

    application = app_name(haystack)
    if application:
        return application, "other"

    name = Path(args_executable).name.strip("()") or "Unknown"
    if comm.startswith(("/System/", "/usr/libexec/", "/sbin/")) or "com.apple" in comm:
        return name, "system"
    return name, "other"


def process_role(name, category, args):
    lowered = args.lower()
    if "jest-worker" in lowered:
        return "Test worker"
    if category == "ai":
        return "AI agent / app"
    roles = [
        ("--type=renderer", "Tab / renderer"),
        ("--type=gpu-process", "GPU helper"),
        ("--type=utility", "Utility helper"),
        ("--type=extension", "Extension helper"),
        ("--type=zygote", "Browser helper"),
        ("--type=", "Helper process"),
    ]
    for needle, role in roles:
        if needle in lowered:
            return role
    return "Main process" if category in {"browser", "terminal"} else "Process"


def read_processes():
    output = run_command(["ps", "-axo", "pid=,ppid=,rss=,comm=,args="], timeout=10)
    processes = []
    groups = defaultdict(lambda: {"rss": 0, "count": 0, "category": "other"})

    for line in output.splitlines():
        parts = line.strip().split(None, 4)
        if len(parts) < 5:
            continue
        try:
            pid, ppid, rss_kib = int(parts[0]), int(parts[1]), int(parts[2])
        except ValueError:
            continue
        comm, args = parts[3], parts[4]
        name, category = classify_process(comm, args)
        rss = rss_kib * 1024
        processes.append({
            "pid": pid,
            "ppid": ppid,
            "name": name,
            "category": category,
            "role": process_role(name, category, args),
            "rss": rss,
        })
        groups[name]["rss"] += rss
        groups[name]["count"] += 1
        groups[name]["category"] = category

    processes.sort(key=lambda item: item["rss"], reverse=True)
    group_list = [
        {"name": name, **values}
        for name, values in groups.items()
    ]
    group_list.sort(key=lambda item: item["rss"], reverse=True)
    return processes, group_list


def make_insights(memory, groups):
    insights = []
    tone = memory["pressure_tone"]
    if tone == "critical":
        insights.append({
            "tone": "critical",
            "title": "macOS is under critical memory pressure",
            "text": "Close unused tabs or stop an idle workload. The largest groups below are the best places to start.",
        })
    elif tone == "warning":
        insights.append({
            "tone": "warning",
            "title": "Memory pressure is elevated",
            "text": "Your Mac is reclaiming memory. Watch whether pressure rises as you open more tabs or agent sessions.",
        })
    else:
        insights.append({
            "tone": "normal",
            "title": "Memory pressure is normal",
            "text": "High RAM usage alone is not a problem on macOS. Sustained pressure warnings matter more than a full-looking RAM bar.",
        })

    swap = memory["swap"]
    if swap["used"] >= 1024**3:
        insights.append({
            "tone": "warning" if tone == "normal" else tone,
            "title": "Swap is doing significant work",
            "text": "Swap keeps workloads running but is much slower than RAM. If it remains high after closing workloads, a restart can clear accumulated swap.",
        })

    for group in groups:
        if group["category"] in {"browser", "ai"} and group["rss"] >= 256 * 1024**2:
            kind = "Browser" if group["category"] == "browser" else "AI tool"
            insights.append({
                "tone": "neutral",
                "title": f"{group['name']} is the largest {kind.lower()} group",
                "text": f"{group['count']} related processes are using about {group['rss'] / 1024**3:.1f} GiB of resident memory.",
            })
            break
    return insights[:3]


def collect_snapshot():
    memory = read_memory()
    try:
        processes, groups = read_processes()
    except (OSError, subprocess.SubprocessError):
        processes, groups = [], []
    return {
        "timestamp": time.time(),
        "memory": memory,
        "processes": processes,
        "groups": groups,
        "process_count": len(processes),
        "insights": make_insights(memory, groups),
    }


class Sampler:
    def __init__(self, interval):
        self.interval = interval
        self.current = None
        self.history = deque(maxlen=HISTORY_SIZE)
        self.lock = threading.Lock()
        self.running = True

    def sample(self):
        snapshot = collect_snapshot()
        memory = snapshot["memory"]
        point = {
            "timestamp": snapshot["timestamp"],
            "used_percent": memory["used_percent"],
            "used": memory["used"],
            "swap_used": memory["swap"]["used"],
            "pressure_level": memory["pressure_level"],
        }
        with self.lock:
            self.current = snapshot
            self.history.append(point)

    def run(self):
        while self.running:
            started = time.monotonic()
            self.sample()
            elapsed = time.monotonic() - started
            time.sleep(max(0.5, self.interval - elapsed))

    def get(self):
        with self.lock:
            snapshot = dict(self.current)
            snapshot["history"] = list(self.history)
            snapshot["interval"] = self.interval
            return snapshot


class DashboardHandler(SimpleHTTPRequestHandler):
    sampler = None

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(STATIC_DIR), **kwargs)

    def send_json(self, data, status=200):
        payload = json.dumps(data, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        path = urlsplit(self.path).path
        if path == "/api/snapshot":
            self.send_json(self.sampler.get())
            return
        if path == "/api/health":
            self.send_json({"ok": True})
            return
        if path.startswith("/api/"):
            self.send_json({"error": "Not found"}, status=404)
            return
        if path == "/":
            self.path = "/index.html"
        super().do_GET()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        super().end_headers()

    def log_message(self, format_string, *args):
        if args and str(args[1]).startswith(("4", "5")):
            super().log_message(format_string, *args)


def main():
    parser = argparse.ArgumentParser(description="Visualize this Mac's memory in a local browser dashboard.")
    parser.add_argument("--port", type=int, default=8765, help="Local port (default: 8765)")
    parser.add_argument("--interval", type=float, default=3.0, help="Sampling seconds (default: 3)")
    parser.add_argument("--open", action="store_true", help="Open the dashboard in your browser")
    args = parser.parse_args()

    if platform.system() != "Darwin":
        parser.error("Memory Pulse currently supports macOS only.")

    sampler = Sampler(max(1.0, args.interval))
    sampler.sample()
    DashboardHandler.sampler = sampler
    thread = threading.Thread(target=sampler.run, name="memory-sampler", daemon=True)
    thread.start()

    try:
        server = ThreadingHTTPServer(("127.0.0.1", args.port), DashboardHandler)
    except OSError as error:
        sampler.running = False
        print(f"Could not start on port {args.port}: {error}", file=sys.stderr)
        print(f"Try: python3 {Path(__file__).name} --port {args.port + 1}", file=sys.stderr)
        return 1

    url = f"http://127.0.0.1:{args.port}"
    print(f"Memory Pulse is running at {url}")
    print("Local only · Press Ctrl+C to stop")
    if args.open:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping Memory Pulse…")
    finally:
        sampler.running = False
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
