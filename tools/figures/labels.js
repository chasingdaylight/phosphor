// The labels of the stars, in the drawings and in lists.

const FONT = "Arimo, Arial, Helvetica, sans-serif";
const RAISED = [..."\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079"];

const letterOf = (letter, index) => letter + (RAISED[index] ?? "");

const widths = new Map();

/** Resolves when a canvas can draw the font of the page; what was measured
 * before is of another font. */
const fontLoaded = () =>
  Promise.all(["400", "600", "italic 400"].map((it) => document.fonts.load(`${it} 16px Arimo`)))
    .catch(() => {})
    .then(() => widths.clear());

/** Of the text in the font `g` has; measuring is slow, so only once. */
function widthOf(g, text) {
  const key = g.font + text;
  if (!widths.has(key)) widths.set(key, g.measureText(text).width);
  return widths.get(key);
}

/** Writes each text beside its star, where there is the most room; not at all
 * where there is none. `labels`: {star, text, color}, the first ones first.
 * `lines` are to be kept free, as are the boxes `put`, {x, y, half}. `kept`:
 * where each was the last time, so that it does not jump about. */
function putLabels(g, [width, height], labels, lines, { height: size, put = [], kept = null }) {
  const inside = (it) => it && it[0] >= 0 && it[1] >= 0 && it[0] <= width && it[1] <= height;
  const near = lines.filter(([a, b]) => a && b && (inside(a) || inside(b)));
  const seen = labels.filter((it) => inside(it.star));
  g.font = `600 ${size}px ${FONT}`;
  g.textAlign = "center";
  g.textBaseline = "middle";
  g.lineJoin = "round";
  for (const { star, text, key, color = "#fff" } of seen) {
    const half = widthOf(g, text) / 2;
    // Only these can be in the way.
    const reach = 2 * half + 36;
    let close = null;
    let others = null;
    let best = null;
    let most = -1;
    // Of eight places around the star, the freest.
    for (let n = 0; n < 8; n++) {
      const angle = ((n - 1) * Math.PI) / 4;
      const place = [star[0] + Math.cos(angle) * (8 + half), star[1] + Math.sin(angle) * 15];
      if (place[0] < half || place[0] > width - half || place[1] < 8 || place[1] > height - 8)
        continue;
      let room = 12;
      for (const it of put)
        room = Math.min(
          room,
          Math.max(Math.abs(it.x - place[0]) - it.half - half, Math.abs(it.y - place[1]) - 14),
        );
      if (room <= -0.5) continue;
      close ??= near.filter((it) => distance(star, ...it) < reach);
      others ??= seen.filter(
        (it) =>
          it.star !== star &&
          Math.abs(it.star[0] - star[0]) < reach &&
          Math.abs(it.star[1] - star[1]) < reach,
      );
      for (const it of close) room = Math.min(room, distance(place, ...it));
      for (const it of others)
        room = Math.min(room, Math.hypot(it.star[0] - place[0], it.star[1] - place[1]));
      if (kept?.get(key) === n) room += 6;
      if (room > most + 0.5) {
        most = room;
        best = { place, n };
      }
    }
    if (!best) continue;
    kept?.set(key, best.n);
    const [x, y] = best.place;
    put.push({ x, y, half });
    g.strokeStyle = "#0b1020";
    g.lineWidth = 4;
    g.strokeText(text, x, y);
    g.fillStyle = color;
    g.fillText(text, x, y);
  }
}

/** A star in a list: its letter, its name, what that means, its other names. */
function starEntry({ hr, text, magnitude }, tag = "li") {
  const [[name, meaning, tags], ...others] = NAMES[hr] ?? [["", "", []]];
  const words = meaning ? `: ${tagged(meaning, tags)}` : name ? " (meaning not known)" : "";
  const made = element(
    tag,
    { className: "star" },
    element("i", { textContent: text }),
    element("b", { textContent: name }),
    element("span", { textContent: `${words} \u00b7 ${magnitude.toFixed(1)}` }),
  );
  if (others.length)
    made.append(element("small", { textContent: `also ${others.map(otherName).join(", ")}` }));
  return made;
}

/** A meaning after the languages that its name is from. */
const tagged = (meaning, tags) => `[${tags.join(", ")}] ${meaning}`;

const otherName = ([name, meaning, tags]) =>
  meaning ? `${name} (${tagged(meaning, tags)})` : name;

/** What the tags of these stars stand for. */
function legendOf(those) {
  const used = new Set(those.flatMap(({ hr }) => (NAMES[hr] ?? []).flatMap((it) => it[2])));
  return Object.entries(LANGUAGES)
    .filter(([tag]) => used.has(tag))
    .map(([tag, language]) => `[${tag}] ${language}`)
    .join(", ");
}
