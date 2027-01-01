// What the editor and the exported page share: the sky, and small helpers.

const $ = (name) => document.getElementById(name);
const rad = (degrees) => (degrees * Math.PI) / 180;
const unit = (ra, dec) => [
  Math.cos(rad(dec)) * Math.cos(rad(ra)),
  Math.cos(rad(dec)) * Math.sin(rad(ra)),
  Math.sin(rad(dec)),
];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

const places = new Map(SKY.map(([hr, ra, dec]) => [hr, unit(ra, dec)]));
const magnitudes = new Map(SKY.map(([hr, , , magnitude]) => [hr, magnitude]));
const rings = Object.entries(BORDERS).flatMap(([key, those]) =>
  those.map((ring) => ({ key, line: ring.map((it) => unit(...it)) })),
);

/** How far a point is from the line between two. */
function distance(point, a, b) {
  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  const along = ((point[0] - a[0]) * dx + (point[1] - a[1]) * dy) / (dx * dx + dy * dy || 1);
  const part = Math.max(0, Math.min(1, along));
  return Math.hypot(point[0] - a[0] - part * dx, point[1] - a[1] - part * dy);
}

function stroke(g, a, b) {
  if (!a || !b) return;
  g.beginPath();
  g.moveTo(...a);
  g.lineTo(...b);
  g.stroke();
}

/** The path of a closed line; it is open where a point is null. */
function traceRing(g, points) {
  let on = false;
  g.beginPath();
  for (const point of [...points, points[0]]) {
    if (point) g[on ? "lineTo" : "moveTo"](...point);
    on = Boolean(point);
  }
}

/** Of a star's disk, in pixels. */
const radiusOf = (magnitude, larger = 1) => Math.max(0.7, (6.4 - magnitude) * 0.7) * larger;

const titleOf = (figure) => figure.name + (figure.english ? `, ${figure.english}` : "");

function element(tag, properties = {}, ...children) {
  const made = Object.assign(document.createElement(tag), properties);
  made.append(...children);
  return made;
}

function download(blob, name) {
  const href = URL.createObjectURL(blob);
  element("a", { href, download: name }).click();
  setTimeout(() => URL.revokeObjectURL(href), 1000);
}
