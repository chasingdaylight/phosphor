// What is on a drawing.

let limit = 4;

/** The stars of the region or of the asterism, the brightest first. */
function labelsOf(figure) {
  figure.labels ??= LABELS[figure.key].map(([hr, letter, index, constellation]) => ({
    hr,
    magnitude: magnitudes.get(hr),
    text: letterOf(letter, index) + (figure.asterism && constellation ? ` ${constellation}` : ""),
  }));
  return figure.labels;
}

const labeled = (figure, to = limit) => labelsOf(figure).filter((it) => it.magnitude <= to);
const galleryLimit = () => Number($("faint").value);

function drawBorders(g, figure, size, kind) {
  const at = plotter(figure, size, kind);
  for (const own of [false, true])
    for (const ring of rings) {
      if ((ring.key === figure.key) !== own) continue;
      traceRing(g, ring.line.map(at));
      if (own) {
        g.fillStyle = "#141e38";
        g.fill();
      }
      g.strokeStyle = own ? "#7485b0" : "#2b3650";
      g.lineWidth = own ? 1.5 : 1;
      g.stroke();
    }
}

function drawLabels(g, figure, size, kind) {
  const big = kind === "big" || kind === "gallery";
  const at = starPlotter(figure, size, kind);
  const some =
    kind === "gallery"
      ? labeled(figure, galleryLimit())
      : big
        ? labeled(figure)
        : labelsOf(figure).slice(0, 5);
  const shown =
    kind === "gallery" ? linesOf(figure) : [...poolOf(figure).values()].map((it) => it.line);
  const height = big ? (some.length > 30 ? 14 : 16) : size < 260 ? 12 : 15;
  putLabels(
    g,
    [size, size],
    some.map(({ hr, text }) => ({
      star: at(hr),
      text: big && $("words").checked && NAMES[hr] ? `${text} ${NAMES[hr][0][0]}` : text,
    })),
    shown.map((it) => it.map(at)),
    { height },
  );
}

function begin(canvas, size) {
  const ratio = window.devicePixelRatio || 1;
  canvas.width = canvas.height = size * ratio;
  const g = canvas.getContext("2d");
  g.scale(ratio, ratio);
  g.lineCap = "round";
  return g;
}

function drawStars(g, figure, size, kind) {
  const at = starPlotter(figure, size, kind);
  const larger = kind === "big" ? 1.25 * zoom.scale ** 0.3 : 1;
  g.fillStyle = "#fff";
  for (const [hr, , , magnitude] of SKY) {
    const place = at(hr);
    if (!place || Math.min(...place) < 0 || Math.max(...place) > size) continue;
    g.beginPath();
    g.arc(...place, radiusOf(magnitude, larger), 0, 7);
    g.fill();
  }
}

/** The figure as edited, only its lines. */
function drawTile(canvas, figure, size) {
  const g = begin(canvas, size);
  const at = starPlotter(figure, size, "tile");
  g.lineWidth = 1.2;
  g.strokeStyle = "#9db4d8";
  for (const [a, b] of linesOf(figure)) stroke(g, at(a), at(b));
}

/** The figure as edited with its stars and their names, for the gallery. */
function drawFinished(canvas, figure, size) {
  const g = begin(canvas, size);
  const at = starPlotter(figure, size, "gallery");
  drawBorders(g, figure, size, "gallery");
  g.lineWidth = 2;
  g.strokeStyle = "#9db4d8";
  for (const line of linesOf(figure)) stroke(g, ...line.map(at));
  drawStars(g, figure, size, "gallery");
  drawLabels(g, figure, size, "gallery");
}

/** One of the sets. */
function drawSet(canvas, figure, set, size) {
  const g = begin(canvas, size);
  const at = starPlotter(figure, size, "set");
  drawBorders(g, figure, size, "set");
  g.lineWidth = 2;
  for (const line of figure.sets[set]) {
    g.strokeStyle = $("diff").checked
      ? colorOf(figure, poolOf(figure).get(id(line)).from)
      : "#9db4d8";
    stroke(g, ...line.map(at));
  }
  drawStars(g, figure, size, "set");
  drawLabels(g, figure, size, "set");
}

/** The figure as edited; the lines that are out are dashed, or hidden.
 * `hot`: lines to show thicker; `ring`: a star to mark. */
function drawBig(canvas, figure, size, hot = [], ring = null) {
  const g = begin(canvas, size);
  const at = starPlotter(figure, size, "big");
  const has = new Set(linesOf(figure).map(id));
  drawBorders(g, figure, size, "big");
  drawStars(g, figure, size, "big");
  for (const [key, { line, from }] of poolOf(figure)) {
    const on = has.has(key);
    if (!on && !hot.includes(key) && !$("outs").checked) continue;
    g.globalAlpha = on || hot.includes(key) ? 1 : 0.45;
    g.setLineDash(on ? [] : [4, 6]);
    g.lineWidth = hot.includes(key) ? 6 : on ? 3 : 1.5;
    g.strokeStyle = $("diff").checked ? colorOf(figure, from) : "#9db4d8";
    stroke(g, ...line.map(at));
  }
  g.globalAlpha = 1;
  g.setLineDash([]);
  drawLabels(g, figure, size, "big");
  if (ring && at(ring)) {
    g.strokeStyle = OWN_COLOR;
    g.lineWidth = 2;
    g.beginPath();
    g.arc(...at(ring), 10, 0, 7);
    g.stroke();
  }
}
