// Topics from the prompt → directories and notes in the vaults' Spaces/ whose NAMES match words from the message.
// Usage: node topics.mjs <limit> <vault>... ; prompt on stdin. Prints paths, one per line.
// Matching by stem (first 5–6 letters, diacritics stripped) is enough for inflection: "invoicing" → Invoices, "fakturach" → Faktury.
import { readdirSync, existsSync } from "node:fs";
import { join } from "node:path";

const [limitArg, ...vaults] = process.argv.slice(2);
const limit = Number(limitArg) || 8;
const MAX_DEPTH = 4;
const SKIP_DIRS = new Set(["Archive", "Templates", "Inbox"]);
// Prompt words that are not topics (normalized stems; English and Polish).
const STOP = new Set(["znajd", "linki", "linku", "linko", "rozmo", "prosz", "zrobi", "sprawd", "mozes", "ktore",
  "ktory", "ktora", "jakie", "jakis", "gdzie", "teraz", "potem", "przez", "jeszc", "bardz", "wszys", "dlacz",
  "czemu", "zapis", "notat", "przyg", "pokaz", "napis", "podsu", "dzieki", "wiedz", "about", "which", "where",
  "rozmow", "spotk", "pracy", "praca", "temat", "dwa", "trzy",
  "pleas", "check", "links", "talks", "conver", "meeti", "notes", "there", "these", "those", "could", "would",
  "shoul", "thank", "remem", "previo", "today", "yester", "tomorr"]);

const norm = (s) => s.normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/ł/g, "l").replace(/Ł/g, "L").toLowerCase();
const stemOf = (w) => w.slice(0, w.length >= 7 ? 6 : 5);
const tokens = (s) => norm(s).split(/[^a-z0-9]+/).filter(Boolean);

let input = "";
process.stdin.on("data", (d) => (input += d)).on("end", () => {
  // All-caps words (ABC, API, HTTP) are acronyms and team names, not topics.
  const words = input.split(/[^\p{L}\p{N}]+/u).filter((w) => w && w !== w.toUpperCase()).join(" ");
  const stems = [...new Set(tokens(words).filter((w) => w.length >= 5 && !/^\d+$/.test(w)).map(stemOf))]
    .filter((s) => !STOP.has(s) && !STOP.has(s.slice(0, 5)));
  if (!stems.length) return;

  const hits = []; // {path, score}
  const matches = (name) => {
    const nt = tokens(name.replace(/\.md$/, "").replace(/^\d{4}-\d{2}-\d{2}-?/, "")).filter((t) => t.length >= 4);
    return stems.filter((s) => nt.some((t) => t.startsWith(s))).length;
  };
  const walk = (dir, depth) => {
    let entries;
    try { entries = readdirSync(dir, { withFileTypes: true }); } catch { return; }
    for (const e of entries) {
      if (e.name.startsWith(".")) continue;
      const p = join(dir, e.name);
      if (e.isDirectory()) {
        if (SKIP_DIRS.has(e.name)) continue;
        const n = matches(e.name);
        if (n) hits.push({ path: existsSync(join(p, "INDEX.md")) ? join(p, "INDEX.md") : p + "/", score: n + 0.5 });
        if (depth < MAX_DEPTH) walk(p, depth + 1);
      } else if (e.name.endsWith(".md") && e.name !== "INDEX.md") {
        const n = matches(e.name);
        if (n) hits.push({ path: p, score: n });
      }
    }
  };
  for (const v of vaults) if (v && existsSync(join(v, "Spaces"))) walk(join(v, "Spaces"), 1);

  // Most matched words first, directories before files, then shallower; stable order.
  hits.sort((a, b) => b.score - a.score || a.path.split(/[\\/]/).length - b.path.split(/[\\/]/).length);
  process.stdout.write(hits.slice(0, limit).map((h) => h.path + "\n").join(""));
});
