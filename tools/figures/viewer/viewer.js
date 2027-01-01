// The page: the gallery, and the sky around the figure that is chosen.

const options = { stars: 6, labels: 4 };
const TOGGLES = ["names", "letters", "lines", "others", "titles", "borders"];
const TILE = { stars: 5, labels: 3 };

let current = null;
let eye = null;
let ring = null;
let moving = 0;
const kept = new Map();

const sky = $("sky");
const sizeOf = (canvas) => [canvas.clientWidth, canvas.clientHeight];

/** Once for each picture of the screen, however often it is asked for. */
function paint() {
  paint.asked ??= requestAnimationFrame(() => {
    paint.asked = null;
    if (current) drawSky(sky, eye, current, options, { kept, ring });
    else for (const tile of seen) drawTile(tile);
  });
}

// The gallery.

const seen = new Set();
const tiles = new Map();
const watcher = new IntersectionObserver((changes) => {
  for (const { target, isIntersecting } of changes) seen[isIntersecting ? "add" : "delete"](target);
  if (!current) paint();
});

function drawTile(tile) {
  const figure = tiles.get(tile);
  drawSky(tile.firstChild, eyeOf(figure), figure, options, { alone: true });
}

for (const figure of FIGURES) {
  const tile = element(
    "a",
    { href: `#${figure.key}`, className: "tile" },
    element("canvas"),
    element("b", { textContent: figure.name }),
    element("span", { textContent: figure.english || "asterism" }),
  );
  tiles.set(tile, figure);
  $("tiles").append(tile);
  watcher.observe(tile);
}

// The figure that is chosen is in the address, so the browser's Back works.

const go = (figure) => (location.hash = figure ? figure.key : "");
const step = (by) => go(FIGURES[(FIGURES.indexOf(current) + by + FIGURES.length) % FIGURES.length]);

function arrive() {
  const key = decodeURIComponent(location.hash.slice(1));
  const before = current;
  current = FIGURES.find((it) => it.key === key) ?? null;
  $("gallery").hidden = Boolean(current);
  $("view").hidden = !current;
  for (const it of ["back", "prev", "next"]) $(it).hidden = !current;
  ring = null;
  $("card").hidden = true;
  $("title").replaceChildren(
    ...(current
      ? [current.name, element("small", { textContent: current.english || "asterism" })]
      : ["Constellations", element("small", { textContent: `${FIGURES.length} figures` })]),
  );
  document.title = current ? titleOf(current) : "Constellations";
  if (Boolean(before) !== Boolean(current)) setLimits(current ? limits.view : limits.gallery);
  if (current) {
    listStars();
    $("list").scrollTop = 0;
    if (before) moveTo(eyeOf(current));
    else eye = { ...eyeOf(current) };
    if (!before) scrollTo(0, 0);
  } else if (before) {
    cancelAnimationFrame(moving);
    [...tiles].find(([, it]) => it === before)[0].scrollIntoView({ block: "center" });
  }
  paint();
}

function listStars() {
  const those = labels.get(current.key).filter((it) => it.magnitude <= options.labels);
  const named = those.filter((it) => NAMES[it.hr]).length;
  $("said").textContent =
    `${those.length} stars to magnitude ${options.labels.toFixed(1)}, ${named} named`;
  $("legend").textContent = legendOf(those);
  $("list").replaceChildren(
    ...those.map((it) =>
      Object.assign(starEntry(it), {
        onmouseenter: () => mark(it.hr),
        onmouseleave: () => mark(null),
      }),
    ),
  );
}

function mark(hr) {
  if (ring === hr) return;
  ring = hr;
  paint();
}

/** Turns and zooms to another eye, in half a second. */
function moveTo(to) {
  cancelAnimationFrame(moving);
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) {
    eye = { ...to };
    return paint();
  }
  const from = { ...eye };
  const round = ((((to.ra - from.ra) % 360) + 540) % 360) - 180;
  const start = performance.now();
  const next = (now) => {
    const part = Math.min(1, Math.max(0, (now - start) / 500));
    const eased = part * part * (3 - 2 * part);
    eye.ra = from.ra + round * eased;
    eye.dec = from.dec + (to.dec - from.dec) * eased;
    eye.field = from.field * (to.field / from.field) ** eased;
    paint();
    if (part < 1) moving = requestAnimationFrame(next);
  };
  moving = requestAnimationFrame(next);
}

// The mouse or the fingers on the sky.

const fingers = new Map();
let far = 0;

function zoomBy(factor) {
  cancelAnimationFrame(moving);
  eye.field = Math.min(WIDEST, Math.max(CLOSEST, eye.field * factor));
  paint();
}

function spotOf(event) {
  const box = sky.getBoundingClientRect();
  return [event.clientX - box.left, event.clientY - box.top];
}

function look(event) {
  const spot = spotOf(event);
  const hr = starNear(spot, eye, sizeOf(sky), options.stars);
  mark(hr);
  sky.style.cursor = hr ? "pointer" : "grab";
  const card = $("card");
  card.hidden = !hr;
  if (!hr) return;
  const { text, magnitude } = allLabels.find((it) => it.hr === hr) ?? {
    text: `HR ${hr}`,
    magnitude: magnitudes.get(hr),
  };
  card.replaceChildren(starEntry({ hr, text, magnitude }, "div"));
  const [width, height] = sizeOf(sky);
  card.style.left = `${Math.min(spot[0] + 16, width - card.offsetWidth - 8)}px`;
  card.style.top = `${Math.min(spot[1] + 16, height - card.offsetHeight - 8)}px`;
}

const spread = () => {
  const [a, b] = [...fingers.values()];
  return Math.hypot(a[0] - b[0], a[1] - b[1]);
};

sky.onpointerdown = (event) => {
  if (event.button) return;
  cancelAnimationFrame(moving);
  sky.setPointerCapture(event.pointerId);
  if (!fingers.size) far = 0;
  fingers.set(event.pointerId, spotOf(event));
};
sky.onpointermove = (event) => {
  const last = fingers.get(event.pointerId);
  if (!last) return look(event);
  const now = spotOf(event);
  const apart = fingers.size === 2 ? spread() : 0;
  fingers.set(event.pointerId, now);
  if (apart) {
    far = Infinity;
    return zoomBy(apart / Math.max(1, spread()));
  }
  const [dx, dy] = [now[0] - last[0], now[1] - last[1]];
  far += Math.abs(dx) + Math.abs(dy);
  if (far < 5) return;
  $("card").hidden = true;
  sky.style.cursor = "grabbing";
  const degrees = turn(1 / scaleOf(eye, sizeOf(sky)));
  // Near a pole the sky would spin.
  eye.ra += (dx * degrees) / Math.max(0.15, Math.cos(rad(eye.dec)));
  eye.dec = Math.min(90, Math.max(-90, eye.dec + dy * degrees));
  paint();
};
sky.onpointerup = (event) => {
  if (!fingers.delete(event.pointerId) || fingers.size) return;
  sky.style.cursor = "grab";
  if (far >= 5) return;
  const key = regionAt(spotOf(event), eye, sizeOf(sky));
  if (key) go(FIGURES.find((it) => it.key === key));
};
sky.onpointercancel = (event) => fingers.delete(event.pointerId);
sky.onpointerleave = () => {
  if (fingers.size) return;
  $("card").hidden = true;
  mark(null);
};
sky.addEventListener(
  "wheel",
  (event) => {
    event.preventDefault();
    zoomBy(Math.exp(event.deltaY * 0.0015));
  },
  { passive: false },
);

// The sliders and boxes. The gallery and the sky have limits of their own.

const limits = { gallery: { ...TILE }, view: { stars: 6, labels: 4 } };

function setLimits(those) {
  for (const it of ["stars", "labels"]) {
    options[it] = those[it];
    $(it).value = those[it];
    $(`${it}-said`).textContent = those[it].toFixed(1);
  }
}

for (const it of ["stars", "labels"])
  $(it).oninput = () => {
    const those = current ? limits.view : limits.gallery;
    those[it] = Number($(it).value);
    setLimits(those);
    if (current) listStars();
    paint();
  };
for (const it of TOGGLES) {
  options[it] = $(it).checked;
  $(it).onchange = () => {
    options[it] = $(it).checked;
    paint();
  };
}

// Not by the address, which says the figure.
for (const link of document.querySelectorAll("[data-to]"))
  link.onclick = (event) => {
    event.preventDefault();
    $(link.dataset.to).scrollIntoView({ block: "center" });
  };

$("back").onclick = () => go(null);
$("prev").onclick = () => step(-1);
$("next").onclick = () => step(1);
$("in").onclick = () => zoomBy(1 / 1.4);
$("out").onclick = () => zoomBy(1.4);
$("fit").onclick = () => moveTo(eyeOf(current));
onkeydown = (event) => {
  if (!current || event.target.matches("input[type=range]")) return;
  if (event.ctrlKey || event.altKey || event.metaKey) return;
  if (event.key === "Escape") go(null);
  if (event.key === "ArrowLeft") step(-1);
  if (event.key === "ArrowRight") step(1);
  if (event.key === "+" || event.key === "=") zoomBy(1 / 1.4);
  if (event.key === "-") zoomBy(1.4);
};
onhashchange = arrive;
new ResizeObserver(paint).observe(document.body);

setLimits(limits.gallery);
arrive();
fontLoaded().then(paint);
