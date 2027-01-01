// The sky as seen from its middle: stereographic, north up, east left.

/** Degrees across the smaller side of the drawing. */
const CLOSEST = 3;
const WIDEST = 210;

const stars = SKY.map(([hr, , , magnitude]) => ({ hr, magnitude, place: places.get(hr) })).sort(
  (a, b) => a.magnitude - b.magnitude,
);
/** Of each figure the stars that can be labeled, the brightest first. */
const labels = new Map(
  FIGURES.map(({ key }) => [
    key,
    LABELS[key].map(([hr, letter, index]) => ({
      hr,
      magnitude: magnitudes.get(hr),
      text: letterOf(letter, index),
    })),
  ]),
);
const constellations = FIGURES.filter((it) => !it.asterism);
const allLabels = constellations
  .flatMap((it) => labels.get(it.key))
  .sort((a, b) => a.magnitude - b.magnitude);

const turn = (radians) => (radians * 180) / Math.PI;

/** Pixels to a radian in the middle of a drawing. */
const scaleOf = (eye, [width, height]) =>
  Math.min(width, height) / 4 / Math.tan(rad(eye.field) / 4);

/** A function from a direction to the place on the drawing; null for what is
 * behind. `eye`: the middle of the drawing and its field, in degrees. */
function projection(eye, size) {
  const [ra, dec] = [rad(eye.ra), rad(eye.dec)];
  const middle = unit(eye.ra, eye.dec);
  const east = [-Math.sin(ra), Math.cos(ra), 0];
  const north = [-Math.sin(dec) * Math.cos(ra), -Math.sin(dec) * Math.sin(ra), Math.cos(dec)];
  const scale = scaleOf(eye, size);
  return (direction) => {
    const depth = dot(direction, middle);
    if (depth < -0.6) return null;
    const far = (2 * scale) / (1 + depth);
    return [size[0] / 2 - far * dot(direction, east), size[1] / 2 - far * dot(direction, north)];
  };
}

/** The eye that has all of a figure and its region in view. */
function eyeOf(figure) {
  if (figure.eye) return figure.eye;
  const all = [
    ...figure.lines.flat().map((hr) => places.get(hr)),
    ...rings.filter((it) => it.key === figure.key).flatMap((it) => it.line),
  ];
  const lengthened = (it) => it.map((x) => x / Math.hypot(...it));
  let middle = lengthened([0, 1, 2].map((i) => all.reduce((sum, it) => sum + it[i], 0)));
  const farthest = () => all.reduce((a, b) => (dot(a, middle) < dot(b, middle) ? a : b));
  // Toward what is farthest, by ever smaller steps.
  for (let n = 2; n < 300; n++) {
    const far = farthest();
    middle = lengthened(middle.map((x, i) => x + (far[i] - x) / n));
  }
  figure.eye = {
    ra: turn(Math.atan2(middle[1], middle[0])),
    dec: turn(Math.asin(middle[2])),
    field: Math.max(8, 2.15 * turn(Math.acos(Math.min(1, dot(farthest(), middle))))),
  };
  return figure.eye;
}

/** `figure` is the one that is chosen, or null. `options`: to which magnitude
 * stars and labels go, and what is shown. `alone`: no other figure, and only
 * its own stars have labels. */
function drawSky(canvas, eye, figure, options, { alone = false, kept = null, ring = null } = {}) {
  const size = [canvas.clientWidth, canvas.clientHeight];
  const ratio = window.devicePixelRatio || 1;
  [canvas.width, canvas.height] = size.map((it) => Math.round(it * ratio));
  const g = canvas.getContext("2d");
  g.scale(ratio, ratio);
  g.lineCap = "round";
  const at = projection(eye, size);
  const lineOf = (line) => line.map((hr) => at(places.get(hr)));
  if (options.borders)
    for (const own of [false, true])
      for (const { key, line } of rings) {
        if ((key === figure?.key) !== own) continue;
        traceRing(g, line.map(at));
        g.fillStyle = "#141e38";
        if (own) g.fill();
        g.strokeStyle = own ? "#7485b0" : "#2b3650";
        g.lineWidth = own ? 1.5 : 1;
        g.stroke();
      }
  const drawn = [];
  if (options.lines) {
    const others = alone || !options.others ? [] : constellations.filter((it) => it !== figure);
    for (const it of [...others, ...(figure ? [figure] : [])]) {
      g.strokeStyle = it === figure ? "#9db4d8" : "#46567a";
      g.lineWidth = it === figure ? 2.2 : 1.4;
      for (const line of it.lines.map(lineOf)) {
        stroke(g, ...line);
        drawn.push(line);
      }
    }
  }
  g.fillStyle = "#fff";
  const larger = Math.min(1.8, Math.max(size[0] < 400 ? 0.8 : 0.9, (60 / eye.field) ** 0.3));
  for (const { magnitude, place } of stars) {
    if (magnitude > options.stars) break;
    const spot = at(place);
    if (!spot || spot[0] < 0 || spot[1] < 0 || spot[0] > size[0] || spot[1] > size[1]) continue;
    g.beginPath();
    g.arc(...spot, radiusOf(magnitude, larger), 0, 7);
    g.fill();
  }
  const put = [];
  if (options.titles && !alone) putTitles(g, at, figure, put);
  const own = figure ? labels.get(figure.key) : [];
  const mine = new Set(own.map((it) => it.hr));
  const wanted = alone ? own : [...own, ...allLabels.filter((it) => !mine.has(it.hr))];
  putLabels(
    g,
    size,
    wanted
      .filter((it) => it.magnitude <= Math.min(options.labels, options.stars))
      .map(({ hr, text }) => ({
        key: hr,
        star: at(places.get(hr)),
        text: [options.letters && text, options.names && NAMES[hr]?.[0][0]]
          .filter(Boolean)
          .join(" "),
        color: mine.has(hr) ? "#fff" : "#9aa6bd",
      }))
      .filter((it) => it.text),
    drawn,
    { height: size[0] < 400 ? 12 : 15, put, kept },
  );
  const spot = ring && at(places.get(ring));
  if (spot) {
    g.strokeStyle = "#4adfff";
    g.lineWidth = 2;
    g.beginPath();
    g.arc(...spot, 11, 0, 7);
    g.stroke();
  }
}

/** The names of the constellations, in the middle of each. */
function putTitles(g, at, figure, put) {
  g.font = `italic 16px ${FONT}`;
  g.textAlign = "center";
  g.textBaseline = "middle";
  for (const it of constellations) {
    const { ra, dec } = eyeOf(it);
    const spot = at(unit(ra, dec));
    if (!spot) continue;
    const half = g.measureText(it.name).width / 2;
    if (put.some((a) => Math.abs(a.x - spot[0]) < a.half + half && Math.abs(a.y - spot[1]) < 18))
      continue;
    put.push({ x: spot[0], y: spot[1], half });
    g.fillStyle = it === figure ? "#f2d58a" : "#a08d5c";
    g.fillText(it.name, ...spot);
  }
}

/** The star at a point of the drawing, a brighter one rather than a nearer. */
function starNear(point, eye, size, faintest) {
  const at = projection(eye, size);
  let best = null;
  let least = Infinity;
  for (const { hr, magnitude, place } of stars) {
    if (magnitude > faintest) break;
    const spot = at(place);
    const off = spot ? Math.hypot(spot[0] - point[0], spot[1] - point[1]) : Infinity;
    if (off < 12 && off + magnitude < least) {
      least = off + magnitude;
      best = hr;
    }
  }
  return best;
}

/** The key of the constellation at a point of the drawing. */
function regionAt([x, y], eye, size) {
  const at = projection(eye, size);
  for (const { key, line } of rings) {
    const corners = line.map(at);
    if (corners.includes(null)) continue;
    let inside = false;
    corners.forEach(([ax, ay], i) => {
      const [bx, by] = corners.at(i - 1);
      if (ay > y !== by > y && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) inside = !inside;
    });
    if (inside) return key;
  }
  return null;
}
