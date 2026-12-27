// The big drawing, its star list and its boxes.

const HINT = `<b>Draw a line:</b> drag from one star to another. <b>Put a line in or out:</b> click it or its box; Shift-click takes the longer of two. The name of a group does all of its lines. <b>Zoom:</b> the wheel; drag empty sky to move.`;

/** The slider and the labeled stars, their names and what they mean. */
function starList(figure, light, paint) {
  const said = element("span");
  const slide = element("input", { type: "range", min: 1, max: 6, step: 0.1, value: limit });
  const names = element("ul", {
    id: "names",
    className: "stars",
    ariaLabel: "The labeled stars, their names and what they mean",
  });
  const legend = element("p", { className: "legend", ariaLabel: "The languages of the names" });
  const list = () => {
    const those = labeled(figure);
    const named = those.filter((it) => NAMES[it.hr]).length;
    said.textContent = `Label stars to magnitude ${limit.toFixed(1)} (${those.length}, ${named} named)`;
    legend.textContent = legendOf(those);
    names.replaceChildren(
      ...those.map((it) =>
        Object.assign(starEntry(it), {
          onmouseenter: () => light([], it.hr),
          onmouseleave: () => light([]),
        }),
      ),
    );
  };
  slide.oninput = () => {
    limit = Number(slide.value);
    list();
    paint();
    keep();
  };
  list();
  return [element("label", { id: "range" }, said, slide), names, legend];
}

/** A row of boxes for the lines of each group of sets. */
function groupRows(figure, change, light) {
  const box = element("div", { className: "groups" });
  const has = new Set(linesOf(figure).map(id));
  const pool = poolOf(figure);
  for (const { from, keys } of groupsOf(figure)) {
    const on = keys.filter((it) => has.has(it));
    const color = colorOf(figure, from);
    const what = from[0] === OWN ? "that were drawn here" : `in ${from.join(" and ")}`;
    const word = from.length > 1 ? from.map((it) => it[0]).join("+") : from[0];
    const name = element("button", {
      textContent: word,
      title: `Lines ${what}: ${on.length} of ${keys.length} are in. Click for all or none.`,
      onclick: () => {
        const others = linesOf(figure).filter((it) => !keys.includes(id(it)));
        change(
          on.length === keys.length ? others : [...others, ...keys.map((it) => pool.get(it).line)],
        );
      },
      onmouseenter: () => light(keys),
      onmouseleave: () => light([]),
    });
    name.style.color = color;
    name.dataset.key = `group ${from}`;
    const row = element("div");
    keys.forEach((key, i) => {
      const input = element("input", {
        type: "checkbox",
        checked: has.has(key),
        ariaLabel: `Line ${i + 1} ${what}, HR ${key.replace("-", " to HR ")}`,
        onmouseenter: () => light([key]),
        onmouseleave: () => light([]),
        onfocus: () => light([key]),
        onblur: () => light([]),
        onchange: () => toggle(figure, key, change),
      });
      input.style.accentColor = color;
      input.dataset.key = key;
      row.append(input);
    });
    box.append(name, row);
  }
  return box;
}

function toggle(figure, key, change) {
  const lines = linesOf(figure);
  const left = lines.filter((it) => id(it) !== key);
  change(left.length < lines.length ? left : [...lines, poolOf(figure).get(key).line]);
}

/** The line at a point; of two that overlap the shorter, or the longer. */
function lineAt(figure, size, point, longer) {
  const at = starPlotter(figure, size, "big");
  let best = null;
  let least = Infinity;
  const has = new Set(linesOf(figure).map(id));
  for (const [key, { line }] of poolOf(figure)) {
    if (!$("outs").checked && !has.has(key)) continue;
    const [a, b] = line.map(at);
    if (!a || !b) continue;
    const off = distance(point, a, b);
    const length = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const rank = longer ? (off < 6 ? -length : 1e6 + off) : off + length / 200;
    if (off < 12 && rank < least) {
      least = rank;
      best = key;
    }
  }
  return best;
}

/** The star at a point, a brighter one rather than a nearer one. */
function starAt(figure, size, point) {
  const at = starPlotter(figure, size, "big");
  let best = null;
  let least = Infinity;
  for (const [hr, , , magnitude] of SKY) {
    const place = at(hr);
    const off = place ? Math.hypot(place[0] - point[0], place[1] - point[1]) : Infinity;
    if (off < 14 && off + magnitude < least) {
      least = off + magnitude;
      best = hr;
    }
  }
  return best;
}

/** `change` takes the figure's new lines. */
function makeEditor(figure, change) {
  if (zoom.of !== figure.key) zoom = { scale: 1, x: 0, y: 0, of: figure.key };
  const canvas = element("canvas");
  const panel = element("div", { className: "panel big" }, canvas);
  const size = () => canvas.clientWidth;
  const paint = (hot, ring) => drawBig(canvas, figure, size(), hot, ring);
  const light = (keys, ring) => {
    paint(keys, ring);
    for (const it of rows.querySelectorAll("input"))
      it.classList.toggle("hot", keys.includes(it.dataset.key));
  };
  const rows = groupRows(figure, change, light);
  const zoomBy = (factor, x = size() / 2, y = size() / 2) => {
    const scale = Math.max(1, Math.min(12, zoom.scale * factor));
    zoom.x += (x / size() - 0.5) * (1 / zoom.scale - 1 / scale);
    zoom.y += (y / size() - 0.5) * (1 / zoom.scale - 1 / scale);
    zoom.scale = scale;
    if (scale === 1) zoom.x = zoom.y = 0;
    paint();
  };
  const button = (textContent, title, onclick) =>
    element("button", { textContent, title, onclick });
  const buttons = element(
    "div",
    { className: "row" },
    button("None", "Take all lines out", () => change([])),
    button("+", "Zoom in", () => zoomBy(1.5)),
    button("\u2212", "Zoom out", () => zoomBy(1 / 1.5)),
    button("Fit", "Show all of it", () => zoomBy(0)),
  );
  const count = `${linesOf(figure).length} of ${poolOf(figure).size} lines`;
  const side = element(
    "div",
    { id: "side" },
    ...starList(figure, light, paint),
    element("div", {}, element("b", { textContent: count }), rows, buttons),
    element("p", { innerHTML: HINT }),
  );
  followPointer(canvas, figure, { size, paint, light, zoomBy, change });
  return { panel, side, paint };
}

function followPointer(canvas, figure, { size, paint, light, zoomBy, change }) {
  // A press: where it began, where it was last, its star, if it has moved.
  let press = null;
  let over = "";
  const spot = (event) => {
    const box = canvas.getBoundingClientRect();
    return [event.clientX - box.left, event.clientY - box.top];
  };
  canvas.onwheel = (event) => {
    event.preventDefault();
    zoomBy(Math.exp(-event.deltaY * 0.0015), ...spot(event));
  };
  canvas.onpointerleave = () => {
    if (press) return;
    over = "";
    light([]);
  };
  canvas.onpointerdown = (event) => {
    if (event.button) return;
    const start = spot(event);
    press = { start, last: start, star: starAt(figure, size(), start), moved: false };
    canvas.setPointerCapture(event.pointerId);
  };
  canvas.onpointermove = (event) => {
    const now = spot(event);
    const star = starAt(figure, size(), now);
    if (!press) {
      const line = lineAt(figure, size(), now, event.shiftKey);
      if (over !== `${line} ${star}`) light(line ? [line] : [], star);
      over = `${line} ${star}`;
      canvas.style.cursor = star ? "crosshair" : line ? "pointer" : "grab";
      return;
    }
    const far = Math.hypot(now[0] - press.start[0], now[1] - press.start[1]);
    if (!press.moved && far < (press.star ? 14 : 4)) return;
    press.moved = true;
    if (press.star) {
      const at = starPlotter(figure, size(), "big");
      const to = star && star !== press.star ? star : null;
      paint([], to ?? press.star);
      const g = canvas.getContext("2d");
      g.strokeStyle = OWN_COLOR;
      g.lineWidth = 3;
      stroke(g, at(press.star), to ? at(to) : now);
    } else {
      zoom.x -= (now[0] - press.last[0]) / size() / zoom.scale;
      zoom.y -= (now[1] - press.last[1]) / size() / zoom.scale;
      press.last = now;
      canvas.style.cursor = "grabbing";
      paint();
    }
  };
  canvas.onpointercancel = () => {
    press = null;
    paint();
  };
  canvas.onpointerup = (event) => {
    if (!press) return;
    const { star, moved } = press;
    press = null;
    const now = spot(event);
    if (!moved) {
      const key = lineAt(figure, size(), now, event.shiftKey);
      if (key) toggle(figure, key, change);
      return;
    }
    if (!star) return;
    const to = starAt(figure, size(), now);
    if (!to || to === star) {
      paint();
      return;
    }
    const line = [star, to].sort((a, b) => a - b);
    if (!poolOf(figure).has(id(line))) {
      (drawn[figure.key] ??= []).push(line);
      delete figure.pool;
    }
    if (!linesOf(figure).some((it) => id(it) === id(line))) change([...linesOf(figure), line]);
  };
}
