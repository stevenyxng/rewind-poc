import { initializeApp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js";
import {
  getAuth, GoogleAuthProvider, onAuthStateChanged, signInWithPopup, signOut,
} from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";
import {
  getFirestore, collection, doc, query, where, orderBy, limit, onSnapshot, setDoc,
  serverTimestamp, Timestamp,
} from "https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js";
import { firebaseConfig, ADMIN_EMAILS } from "./firebase-config.js";
import { ci95, dayKey, groupBy, mean, median, selfTest, toCSV } from "./stats.js";

if (new URLSearchParams(location.search).has("selftest")) {
  document.title = selfTest() ? "selftest PASS" : "selftest FAIL";
}

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);
const $ = (id) => document.getElementById(id);

const LIVE_WINDOW_MS = 2 * 60 * 1000;
const METRICS = [
  ["duration_s", "Session length (s)"],
  ["detent_ticks", "Detent ticks"],
  ["button_presses", "Button presses"],
  ["spins", "Spins"],
  ["bumps", "Bumps"],
  ["mean_tick_rate", "Mean tick rate (/s)"],
];
const VARIANT_COLORS = { control: "#2f6fde", B: "#e0782f" };

let presence = [];
let sessions = [];
let unsubscribers = [];
let sessionsUnsub = null;
const charts = {};

// ---------- Auth gate ----------

$("sign-in").onclick = () => signInWithPopup(auth, new GoogleAuthProvider()).catch((e) => {
  $("gate-error").textContent = e.message;
});
$("sign-out").onclick = () => signOut(auth);

onAuthStateChanged(auth, (user) => {
  stopListeners();
  const allowed = user && ADMIN_EMAILS.includes(user.email);
  $("gate").hidden = Boolean(allowed);
  $("dashboard").hidden = !allowed;
  $("sign-out").hidden = !user;
  $("user-email").textContent = user ? user.email : "";
  $("gate-error").textContent = user && !allowed ? `${user.email} is not on the Rewind team list.` : "";
  $("project-line").textContent = allowed ? `Live data · Firebase project ${firebaseConfig.projectId}` : "Not signed in";
  if (allowed) startListeners();
});

function stopListeners() {
  unsubscribers.forEach((u) => u());
  unsubscribers = [];
  sessionsUnsub?.();
  sessionsUnsub = null;
}

function startListeners() {
  unsubscribers.push(onSnapshot(
    query(collection(db, "presence"), orderBy("last_seen", "desc"), limit(100)),
    (snap) => { presence = snap.docs.map((d) => ({ uid: d.id, ...d.data() })); renderLive(); },
    showError,
  ));
  unsubscribers.push(onSnapshot(doc(db, "config/app"), (snap) => renderConfig(snap.data()), showError));
  subscribeSessions();
}

function subscribeSessions() {
  sessionsUnsub?.();
  const days = Number($("range").value);
  const since = Timestamp.fromMillis(Date.now() - days * 24 * 3600 * 1000);
  sessionsUnsub = onSnapshot(
    query(collection(db, "sessions"), where("created_at", ">=", since), orderBy("created_at")),
    (snap) => {
      sessions = snap.docs.map((d) => {
        const data = d.data();
        return { id: d.id, ...data, created_at: data.created_at?.toDate() ?? new Date() };
      });
      renderSessions();
    },
    showError,
  );
}

function showError(error) {
  const target = $("dashboard").hidden ? $("gate-error") : $("dashboard-error");
  target.textContent = `Error: ${error.message}`;
  target.hidden = false;
  console.error(error);
}

// ---------- Filters ----------

$("range").onchange = subscribeSessions;
$("include-debug").onchange = () => { renderLive(); renderSessions(); };

const includeDebug = () => $("include-debug").checked;
const visible = (rows) => rows.filter((r) => includeDebug() || r.build !== "debug");

// ---------- Live ----------

function renderLive() {
  const now = Date.now();
  const live = visible(presence).filter((p) => p.active && p.last_seen && now - p.last_seen.toMillis() < LIVE_WINDOW_MS);
  $("kpi-active").textContent = live.length;
  $("live-rows").innerHTML = live.length
    ? live.map((p) => `<tr>
        <td><code>${esc(p.uid.slice(0, 6))}</code></td>
        <td>${variantTag(p.variant)}</td>
        <td>${esc(p.screen ?? "")}</td>
        <td>${esc(p.app_version ?? "")}</td>
        <td>${esc(p.build ?? "")}</td>
        <td>${Math.round((now - p.last_seen.toMillis()) / 1000)} s ago</td>
      </tr>`).join("")
    : `<tr><td colspan="6" class="hint">Nobody has the app open right now.</td></tr>`;
}
setInterval(renderLive, 10_000);

// ---------- Sessions: KPIs, trends, A/B ----------

function renderSessions() {
  const rows = visible(sessions);
  $("kpi-sessions").textContent = rows.length;
  $("kpi-users").textContent = new Set(rows.map((r) => r.uid)).size;
  $("kpi-median").textContent = rows.length ? `${Math.round(median(rows.map((r) => r.duration_s ?? 0)))} s` : "–";

  const days = dayRange(Number($("range").value));
  const byDayVariant = (variant) => groupBy(rows.filter((r) => (r.variant ?? "control") === variant), (r) => dayKey(r.created_at));
  const variants = ["control", "B"];

  drawChart("chart-sessions", "bar", days, variants.map((v) => {
    const g = byDayVariant(v);
    return { label: v, data: days.map((d) => g.get(d)?.length ?? 0), backgroundColor: VARIANT_COLORS[v], stack: "s" };
  }), { scales: { x: { stacked: true }, y: { stacked: true, beginAtZero: true, ticks: { precision: 0 } } } });

  const byDay = groupBy(rows, (r) => dayKey(r.created_at));
  drawChart("chart-duration", "line", days, [{
    label: "median s",
    data: days.map((d) => (byDay.has(d) ? median(byDay.get(d).map((r) => r.duration_s ?? 0)) : null)),
    borderColor: "#2f6fde", spanGaps: true,
  }]);
  drawChart("chart-bumps", "line", days, [{
    label: "bumps / 100 ticks",
    data: days.map((d) => {
      const g = byDay.get(d);
      if (!g) return null;
      const ticks = g.reduce((a, r) => a + (r.detent_ticks ?? 0), 0);
      return ticks ? (100 * g.reduce((a, r) => a + (r.bumps ?? 0), 0)) / ticks : null;
    }),
    borderColor: "#9a5b00", spanGaps: true,
  }]);

  renderAB(rows.filter((r) => r.config_source === "remote"));
}

function renderAB(rows) {
  const groups = groupBy(rows, (r) => r.variant ?? "control");
  const variants = ["control", "B"];
  $("ab-head").innerHTML = `<tr><th>Metric</th>${variants.map((v) => `<th class="num">${variantTag(v)}</th>`).join("")}<th class="num">B vs control</th></tr>`;

  const countRow = (label, f) => `<tr><td>${label}</td>${variants.map((v) => `<td class="num">${f(groups.get(v) ?? [])}</td>`).join("")}<td></td></tr>`;
  const metricRows = METRICS.map(([key, label]) => {
    const values = variants.map((v) => (groups.get(v) ?? []).map((r) => Number(r[key] ?? 0)));
    const [control, b] = values.map(mean);
    const diff = control ? `${b - control >= 0 ? "+" : ""}${(((b - control) / control) * 100).toFixed(0)}%` : "–";
    return `<tr><td>${label}</td>${values.map((xs) => `<td class="num">${xs.length ? `${mean(xs).toFixed(1)} ± ${ci95(xs).toFixed(1)}` : "–"}</td>`).join("")}<td class="num">${values.every((xs) => xs.length) ? diff : "–"}</td></tr>`;
  });
  $("ab-rows").innerHTML = [
    countRow("Users", (g) => new Set(g.map((r) => r.uid)).size),
    countRow("Sessions", (g) => g.length),
    ...metricRows,
  ].join("");

  const small = variants.filter((v) => (groups.get(v)?.length ?? 0) < 30);
  $("ab-warning").textContent = small.length
    ? `Fewer than 30 sessions in ${small.join(" and ")}: differences are not reliable yet.`
    : "";
}

function dayRange(days) {
  const out = [];
  for (let i = days - 1; i >= 0; i--) out.push(dayKey(new Date(Date.now() - i * 24 * 3600 * 1000)));
  return out;
}

function drawChart(id, type, labels, datasets, extra = {}) {
  charts[id]?.destroy();
  charts[id] = new Chart($(id), {
    type,
    data: { labels: labels.map((d) => d.slice(5)), datasets },
    options: {
      animation: false,
      plugins: { legend: { display: datasets.length > 1 } },
      scales: { y: { beginAtZero: true } },
      ...extra,
    },
  });
}

// ---------- Controls ----------

$("rollout").oninput = () => { $("rollout-value").textContent = $("rollout").value; };

function renderConfig(config) {
  if (!config) {
    $("config-meta").textContent = "config/app doesn't exist yet. Saving creates it (app defaults: ads off, rollout 0%).";
    return;
  }
  $("ads-enabled").checked = Boolean(config.adsEnabled);
  $("rollout").value = config.rolloutB ?? 0;
  $("rollout-value").textContent = config.rolloutB ?? 0;
  const when = config.updatedAt?.toDate().toLocaleString() ?? "";
  $("config-meta").textContent = config.updatedBy ? `Last changed by ${config.updatedBy} · ${when}` : "";
}

$("controls").onsubmit = async (event) => {
  event.preventDefault();
  const adsEnabled = $("ads-enabled").checked;
  const rolloutB = Number($("rollout").value);
  if (!confirm(`Apply to all users?\n\nAds: ${adsEnabled ? "ON" : "OFF"}\nVariant B rollout: ${rolloutB}%`)) return;
  try {
    await setDoc(doc(db, "config/app"), {
      adsEnabled, rolloutB, updatedBy: auth.currentUser.email, updatedAt: serverTimestamp(),
    });
  } catch (e) {
    showError(e);
  }
};

// ---------- Export ----------

$("export").onclick = () => {
  const rows = visible(sessions).map(({ created_at, ...rest }) => ({ created_at: created_at.toISOString(), ...rest }));
  const blob = new Blob([toCSV(rows)], { type: "text/csv" });
  const link = Object.assign(document.createElement("a"), {
    href: URL.createObjectURL(blob),
    download: `rewind-sessions-${dayKey(new Date())}.csv`,
  });
  link.click();
  URL.revokeObjectURL(link.href);
};

// ---------- Helpers ----------

function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
}

function variantTag(v) {
  const name = v === "B" ? "B" : "control";
  return `<span class="tag ${name}">${name}</span>`;
}
