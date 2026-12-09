"use strict";

const state = {
  snapshot: null,
  paused: false,
  filter: "all",
  search: "",
  timer: null,
  failures: 0,
};

const $ = (id) => document.getElementById(id);
const categoryNames = {
  browser: "Browser",
  ai: "AI tool",
  development: "Development",
  terminal: "Terminal",
  system: "macOS system",
  other: "Application",
};

function formatBytes(bytes, precision) {
  if (!Number.isFinite(bytes)) return "—";
  const gib = bytes / 1024 ** 3;
  if (gib >= 1) return `${gib.toFixed(precision ?? (gib >= 10 ? 1 : 2))} GB`;
  const mib = bytes / 1024 ** 2;
  return `${mib.toFixed(mib >= 100 ? 0 : 1)} MB`;
}

function setText(id, text) {
  $(id).textContent = text;
}

function escapeHtml(value) {
  return String(value).replace(/[&<>'"]/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", "'": "&#39;", '"': "&quot;",
  })[character]);
}

function formatTime(timestamp) {
  return new Date(timestamp * 1000).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" });
}

function renderPressure(memory) {
  const banner = $("pressure-banner");
  banner.className = `pressure-banner ${memory.pressure_tone}`;
  const content = {
    normal: ["✓", "Memory pressure is normal", "macOS has enough reclaimable memory. Keep watching how your workload changes it."],
    warning: ["!", "Memory pressure is elevated", "Your Mac is working to reclaim memory. Consider closing tabs or an idle workload."],
    critical: ["!", "Critical memory pressure", "This is when slowdowns and low-memory warnings appear. Start with the largest groups below."],
    unknown: ["?", "Memory pressure is unavailable", "RAM and process information is still available, but macOS did not return a pressure level."],
  }[memory.pressure_tone];
  setText("pressure-icon", content[0]);
  setText("pressure-title", content[1]);
  setText("pressure-description", content[2]);
  setText("free-percent", `${memory.free_percent}%`);
}

function renderMetrics(snapshot) {
  const { memory } = snapshot;
  const swap = memory.swap;
  const browsers = snapshot.groups.filter((group) => group.category === "browser");
  const browserCount = browsers.reduce((sum, group) => sum + group.count, 0);

  setText("ram-used", formatBytes(memory.used));
  setText("ram-total", `of ${formatBytes(memory.total)} total`);
  setText("ram-percent", `${Math.round(memory.used_percent)}%`);
  setText("ram-available", formatBytes(memory.available));
  setText("swap-used", formatBytes(swap.used));
  setText("swap-total", `of ${formatBytes(swap.total)} allocated`);
  setText("swap-percent", `${swap.used_percent}%`);
  setText("process-count", snapshot.process_count.toLocaleString());
  setText("browser-process-count", `${browserCount} browser processes`);
  $("ram-track").style.width = `${memory.used_percent}%`;
  $("available-track").style.width = `${100 - memory.used_percent}%`;
  $("swap-track").style.width = `${swap.used_percent}%`;
  $("process-dots").innerHTML = Array.from({ length: Math.min(36, Math.max(8, Math.round(snapshot.process_count / 10))) }, () => "<span></span>").join("");
}

function renderBreakdown(memory) {
  setText("total-badge", `${formatBytes(memory.total)} total`);
  setText("gauge-percent", `${Math.round(memory.used_percent)}%`);
  $("memory-gauge").style.setProperty("--used", `${Math.min(100, memory.used_percent) * 3.1}deg`);
  setText("active-memory", formatBytes(memory.active));
  setText("wired-memory", formatBytes(memory.wired));
  setText("compressed-memory", formatBytes(memory.compressed));
  setText("available-memory", formatBytes(memory.available));
}

function renderHistory(history) {
  const width = 720;
  const top = 10;
  const bottom = 210;
  const points = history.map((point, index) => ({
    x: history.length === 1 ? 0 : index / (history.length - 1) * width,
    y: bottom - Math.min(100, Math.max(0, point.used_percent)) / 100 * (bottom - top),
    point,
  }));
  const line = points.map((point, index) => `${index ? "L" : "M"}${point.x.toFixed(1)},${point.y.toFixed(1)}`).join(" ");
  $("history-line").setAttribute("d", points.length === 1 ? `${line} L${width},${points[0].y}` : line);
  $("history-area").setAttribute("d", points.length ? `${points.length === 1 ? `${line} L${width},${points[0].y}` : line} L${width},${bottom} L0,${bottom} Z` : "");
  $("pressure-points").innerHTML = points
    .filter(({ point }) => point.pressure_level === 2 || point.pressure_level === 4)
    .map(({ x, y, point }) => `<circle class="pressure-point" cx="${x}" cy="${y}" r="3" fill="${point.pressure_level === 4 ? "#ff7d7d" : "#f4bd6a"}"><title>${point.pressure_level === 4 ? "Critical" : "Warning"} pressure · ${point.used_percent}% RAM used</title></circle>`)
    .join("");
  if (history.length) {
    setText("history-start", formatTime(history[0].timestamp));
    const minutes = Math.max(0, Math.round((history.at(-1).timestamp - history[0].timestamp) / 60));
    setText("history-duration", minutes ? `${minutes} min recorded` : "Building history");
  }
}

function renderGroups(groups) {
  const visible = groups.slice(0, 7);
  const maximum = visible[0]?.rss || 1;
  $("group-list").innerHTML = visible.map((group) => `
    <div class="group-row" data-category="${escapeHtml(group.category)}">
      <div class="group-name"><strong title="${escapeHtml(group.name)}">${escapeHtml(group.name)}</strong><span>${group.count} process${group.count === 1 ? "" : "es"}</span></div>
      <div class="group-track"><span style="width:${Math.max(1.5, group.rss / maximum * 100)}%"></span></div>
      <div class="group-value">${formatBytes(group.rss)}</div>
    </div>
  `).join("") || '<div class="empty-state">No process information available.</div>';
}

function renderInsights(insights) {
  $("insights-list").innerHTML = insights.map((insight) => `
    <div class="insight" data-tone="${escapeHtml(insight.tone)}">
      <span class="insight-mark"></span>
      <div><strong>${escapeHtml(insight.title)}</strong><p>${escapeHtml(insight.text)}</p></div>
    </div>
  `).join("");
}

function initials(name) {
  return name.split(/\s+/).slice(0, 2).map((part) => part[0] || "").join("");
}

function renderProcesses() {
  if (!state.snapshot) return;
  const processes = state.snapshot.processes;
  for (const filter of ["all", "browser", "ai", "development", "terminal"]) {
    const count = filter === "all" ? processes.length : processes.filter((process) => process.category === filter).length;
    setText(`filter-count-${filter}`, count);
  }
  const query = state.search.toLowerCase();
  const filtered = processes.filter((process) => {
    const inCategory = state.filter === "all" || process.category === state.filter;
    const inSearch = !query || `${process.name} ${process.role} ${process.pid}`.toLowerCase().includes(query);
    return inCategory && inSearch;
  });
  const visible = filtered.slice(0, 60);
  $("process-table").innerHTML = visible.map((process) => `
    <tr>
      <td><div class="process-name"><span class="app-icon" data-category="${process.category}">${escapeHtml(initials(process.name))}</span><div class="process-name-text"><strong>${escapeHtml(process.name)}</strong><span>${escapeHtml(process.role)}</span></div></div></td>
      <td><span class="category-label" data-category="${process.category}">${categoryNames[process.category] || "Application"}</span></td>
      <td>${process.pid}</td>
      <td class="memory-column">${formatBytes(process.rss)}</td>
    </tr>
  `).join("") || '<tr><td colspan="4" class="empty-state">No processes match this filter.</td></tr>';
  setText("process-showing", `Showing ${visible.length} of ${filtered.length} matching processes`);
}

function render(snapshot) {
  state.snapshot = snapshot;
  renderPressure(snapshot.memory);
  renderMetrics(snapshot);
  renderBreakdown(snapshot.memory);
  renderHistory(snapshot.history);
  renderGroups(snapshot.groups);
  renderInsights(snapshot.insights);
  renderProcesses();
  setText("updated-at", `Updated ${formatTime(snapshot.timestamp)} · every ${snapshot.interval}s`);
}

async function fetchSnapshot() {
  if (state.paused || document.hidden) return;
  try {
    const response = await fetch("/api/snapshot", { cache: "no-store" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const snapshot = await response.json();
    state.failures = 0;
    $("live-dot").className = "live-dot";
    setText("live-label", "Live");
    render(snapshot);
    schedule(snapshot.interval * 1000);
  } catch (error) {
    state.failures += 1;
    $("live-dot").className = "live-dot error";
    setText("live-label", "Reconnecting");
    setText("updated-at", "Waiting for the local server…");
    schedule(Math.min(10000, 1500 * state.failures));
  }
}

function schedule(delay) {
  clearTimeout(state.timer);
  if (!state.paused) state.timer = setTimeout(fetchSnapshot, delay);
}

$("pause-button").addEventListener("click", () => {
  state.paused = !state.paused;
  clearTimeout(state.timer);
  $("live-dot").className = `live-dot${state.paused ? " paused" : ""}`;
  setText("live-label", state.paused ? "Paused" : "Live");
  $("pause-button").setAttribute("aria-label", state.paused ? "Resume updates" : "Pause updates");
  $("pause-button").title = state.paused ? "Resume updates" : "Pause updates";
  $("pause-icon").innerHTML = state.paused ? '<path d="m8 5 11 7-11 7Z"/>' : '<path d="M8 5v14M16 5v14"/>';
  if (!state.paused) fetchSnapshot();
});

document.querySelectorAll(".filter").forEach((button) => {
  button.addEventListener("click", () => {
    document.querySelectorAll(".filter").forEach((item) => item.classList.remove("active"));
    button.classList.add("active");
    state.filter = button.dataset.filter;
    renderProcesses();
  });
});

$("process-search").addEventListener("input", (event) => {
  state.search = event.target.value.trim();
  renderProcesses();
});

document.addEventListener("visibilitychange", () => {
  if (!document.hidden && !state.paused) fetchSnapshot();
});

fetchSnapshot();
