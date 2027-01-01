// The lines of the sets and of the edited figures.

const OWN = "Own";
const KEY = "phosphor-figures";
// One for each set, then those of more than one, of all and of none.
const SET_COLORS = ["#6ec5ff", "#fff04a", "#c79bff", "#ff8a1f", "#ff7ab8", "#b7e05a"];
const SOME_COLOR = "#e6eaf2";
const ALL_COLOR = "#4be37a";
const OWN_COLOR = "#4adfff";

/** Lines and notes by figure; only of figures that were changed. */
let edited = {};
let notes = {};
/** Lines that were drawn, by figure, whether they are in or not. */
let drawn = {};

const id = (line) => line.join("-");
const sorted = (lines) => [...lines].sort((a, b) => a[0] - b[0] || a[1] - b[1]);
const same = (a, b) => sorted(a).map(id).join() === sorted(b).map(id).join();

/** Every line that a figure can have, with the sets that have it. */
function poolOf(figure) {
  if (figure.pool) return figure.pool;
  const pool = new Map();
  for (const set of SETS)
    for (const line of figure.sets[set] ?? []) {
      if (!pool.has(id(line))) pool.set(id(line), { line, from: [] });
      pool.get(id(line)).from.push(set);
    }
  for (const line of [...(drawn[figure.key] ?? []), ...(edited[figure.key] ?? [])])
    if (!pool.has(id(line))) pool.set(id(line), { line, from: [OWN] });
  figure.pool = pool;
  return pool;
}

const linesOf = (figure) => edited[figure.key] ?? figure.sets[SETS[0]] ?? [];

function setLines(figure, lines) {
  if (same(lines, figure.sets[SETS[0]] ?? [])) delete edited[figure.key];
  else edited[figure.key] = sorted(lines);
}

function colorOf(figure, from) {
  if (from[0] === OWN) return OWN_COLOR;
  if (from.length === 1) return SET_COLORS[SETS.indexOf(from[0]) % SET_COLORS.length];
  return from.length === Object.keys(figure.sets).length ? ALL_COLOR : SOME_COLOR;
}

/** The lines by the sets that have them, those of most sets first. */
function groupsOf(figure) {
  const groups = new Map();
  for (const [key, { from }] of poolOf(figure)) {
    if (!groups.has(from.join())) groups.set(from.join(), { from, keys: [] });
    groups.get(from.join()).keys.push(key);
  }
  return [...groups.values()].sort(
    (a, b) => (a.from[0] === OWN) - (b.from[0] === OWN) || b.from.length - a.from.length,
  );
}

function saved() {
  const lines = {};
  for (const figure of FIGURES)
    if (edited[figure.key])
      lines[figure.key] = linesOf(figure).map((line) => ({
        stars: line,
        from: poolOf(figure).get(id(line)).from,
      }));
  return { lines, notes };
}

function open(file) {
  edited = {};
  drawn = {};
  notes = file.notes ?? {};
  for (const figure of FIGURES) {
    delete figure.pool;
    const lines = file.lines[figure.key];
    if (!lines) continue;
    const pairs = lines.map((it) => it.stars);
    if (!pairs.flat().every((hr) => places.has(hr))) throw new Error("unknown star");
    drawn[figure.key] = lines.filter((it) => it.from?.[0] === OWN).map((it) => it.stars);
    setLines(figure, pairs);
  }
}
