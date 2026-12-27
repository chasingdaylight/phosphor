// Where the sky is on the editor's drawings.

/** One view for all sets of a figure, as in the sky: north up, east left.
 * `whole`: all of the constellation's region is in it, not only its figure. */
function viewOf(figure, whole) {
  figure.views ??= {};
  if (figure.views[whole]) return figure.views[whole];
  const ends = [...new Set(Object.values(figure.sets).flat(2))].map((hr) => places.get(hr));
  const edge = whole ? rings.filter((it) => it.key === figure.key).flatMap((it) => it.line) : [];
  let center = [0, 1, 2].map((i) =>
    (edge.length ? edge : ends).reduce((sum, it) => sum + it[i], 0),
  );
  const length = Math.hypot(...center);
  center = center.map((it) => it / length);
  const ra = Math.atan2(center[1], center[0]);
  const dec = Math.asin(center[2]);
  const east = [-Math.sin(ra), Math.cos(ra), 0];
  const north = [-Math.sin(dec) * Math.cos(ra), -Math.sin(dec) * Math.sin(ra), Math.cos(dec)];
  // Stereographic; null for what is behind.
  const flat = (it) => {
    const depth = dot(it, center);
    if (depth < -0.3) return null;
    const scale = 2 / (1 + depth);
    return [-scale * dot(it, east), -scale * dot(it, north)];
  };
  const all = [...ends, ...edge].map(flat).filter(Boolean);
  const low = [0, 1].map((i) => Math.min(...all.map((it) => it[i])));
  const high = [0, 1].map((i) => Math.max(...all.map((it) => it[i])));
  figure.views[whole] = {
    flat,
    middle: [0, 1].map((i) => (low[i] + high[i]) / 2),
    reach: Math.max(high[0] - low[0], high[1] - low[1]) / 2 || 0.01,
  };
  return figure.views[whole];
}

/** What part of the sky the big drawing shows. */
let zoom = { scale: 1, x: 0, y: 0, of: null };

/** A function from a direction to the place on a drawing, or null.
 * `kind`: "tile" shows the figure only, "big" is zoomed. */
function plotter(figure, size, kind) {
  const region = kind !== "tile" && $("whole").checked;
  const view = viewOf(figure, region);
  const scale = ((size / 2) * (region && !figure.asterism ? 0.94 : 0.86)) / view.reach;
  const lens = kind === "big" ? zoom : { scale: 1, x: 0, y: 0 };
  return (direction) => {
    const flat = view.flat(direction);
    if (!flat) return null;
    return [0, 1].map((i) => {
      const off = (flat[i] - view.middle[i]) * scale - [lens.x, lens.y][i] * size;
      return size / 2 + off * lens.scale;
    });
  };
}

function starPlotter(figure, size, kind) {
  const at = plotter(figure, size, kind);
  return (hr) => at(places.get(hr));
}
