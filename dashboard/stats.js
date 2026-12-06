// Pure helpers (no Firebase, no DOM). Open the dashboard with ?selftest to run selfTest().

// 32-bit FNV-1a of the UTF-8 bytes, mod 100. Must match VariantBucket in AppFlags.swift.
export function bucket(uid) {
  let hash = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(uid)) {
    hash ^= byte;
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash % 100;
}

export function variantFor(uid, rolloutB) {
  return bucket(uid) < rolloutB ? "B" : "control";
}

export function mean(xs) {
  return xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : 0;
}

export function median(xs) {
  if (!xs.length) return 0;
  const s = [...xs].sort((a, b) => a - b);
  const mid = Math.floor(s.length / 2);
  return s.length % 2 ? s[mid] : (s[mid - 1] + s[mid]) / 2;
}

// Half-width of the 95% confidence interval of the mean (normal approximation).
export function ci95(xs) {
  if (xs.length < 2) return 0;
  const m = mean(xs);
  const variance = xs.reduce((a, x) => a + (x - m) ** 2, 0) / (xs.length - 1);
  return 1.96 * Math.sqrt(variance / xs.length);
}

export function groupBy(rows, key) {
  const groups = new Map();
  for (const row of rows) {
    const k = typeof key === "function" ? key(row) : row[key];
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(row);
  }
  return groups;
}

export function dayKey(date) {
  const pad = (n) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export function toCSV(rows) {
  const columns = [...new Set(rows.flatMap((r) => Object.keys(r)))];
  const cell = (v) => {
    const s = v == null ? "" : String(v);
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [columns.join(","), ...rows.map((r) => columns.map((c) => cell(r[c])).join(","))].join("\n");
}

export function selfTest() {
  const checks = [
    // Same vectors as AppFlagsTests.swift.
    ["bucket('')", bucket(""), 61],
    ["bucket('a')", bucket("a"), 20],
    ["bucket('abc')", bucket("abc"), 31],
    ["bucket(uid)", bucket("kZ3pQ9xYw2Nf8Lr1sT6vHq0Ue4Bm"), 57],
    ["variant 57%", variantFor("kZ3pQ9xYw2Nf8Lr1sT6vHq0Ue4Bm", 57), "control"],
    ["variant 58%", variantFor("kZ3pQ9xYw2Nf8Lr1sT6vHq0Ue4Bm", 58), "B"],
    ["median", median([3, 1, 2, 10]), 2.5],
    ["mean", mean([1, 2, 3]), 2],
    ["csv quoting", toCSV([{ a: 'x,"y"' }]), 'a\n"x,""y"""'],
  ];
  const failed = checks.filter(([, got, want]) => got !== want);
  for (const [name, got, want] of checks) {
    console[got === want ? "log" : "error"](`${got === want ? "PASS" : "FAIL"} ${name}: got ${got}, want ${want}`);
  }
  return failed.length === 0;
}
