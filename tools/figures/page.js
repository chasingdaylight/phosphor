// The page: which figure is shown, and what is kept.

let current = 0;

function keep() {
  try {
    localStorage.setItem(KEY, JSON.stringify({ file: saved(), current, limit }));
  } catch {
    // Without storage, only a saved file keeps the changes.
  }
}

function recall() {
  try {
    const kept = JSON.parse(localStorage.getItem(KEY) ?? "null");
    if (!kept) return;
    limit = kept.limit;
    current = Math.min(kept.current, FIGURES.length - 1);
    open(kept.file);
  } catch {
    localStorage.removeItem(KEY);
  }
}

function caption(figure, set) {
  const lines = figure.sets[set];
  const twins = Object.keys(figure.sets).filter((it) => it !== set && same(figure.sets[it], lines));
  const alone = lines.filter((it) => poolOf(figure).get(id(it)).from.length === 1).length;
  const more = twins.length ? `identical to ${twins.join(" and ")}` : `${alone} in no other set`;
  return `${lines.length} lines; ${more}`;
}

function show() {
  const figure = FIGURES[current];
  const change = (lines) => {
    const key = document.activeElement?.dataset.key;
    setLines(figure, lines);
    show();
    const again = [...document.querySelectorAll(".groups [data-key]")].find(
      (it) => it.dataset.key === key,
    );
    if (key && again) again.focus({ preventScroll: true });
  };
  const english = figure.english ? `, ${figure.english}` : "";
  $("name").replaceChildren(
    figure.name + english,
    element("small", { textContent: `${figure.key}, ${current + 1} of ${FIGURES.length}` }),
  );
  $("count").textContent = `${Object.keys(edited).length} changed`;
  const { panel, side, paint } = makeEditor(figure, change);
  const base = element("div", { id: "base" });
  const sets = Object.keys(figure.sets);
  for (const set of sets)
    base.append(
      element(
        "div",
        { className: "panel" },
        element("canvas"),
        element(
          "div",
          { className: "cap" },
          element("b", { textContent: set }),
          element("span", { textContent: caption(figure, set) }),
          element("button", {
            textContent: "Begin with this",
            title: `Give the figure the lines of ${set}`,
            onclick: () => change(figure.sets[set]),
          }),
        ),
      ),
    );
  $("panels").style.setProperty("--sets", Math.max(3, sets.length));
  $("panels").replaceChildren(side, panel, base);
  paint();
  sets.forEach((set, i) => {
    const canvas = base.children[i].querySelector("canvas");
    drawSet(canvas, figure, set, canvas.clientWidth);
  });
  $("note").value = notes[figure.key] ?? "";
  $("undo").disabled = !edited[figure.key];
  showTiles();
  keep();
}

function showTiles() {
  const all = $("all");
  if (!all.children.length)
    FIGURES.forEach((figure, i) =>
      all.append(
        element(
          "button",
          { onclick: () => goTo(i) },
          element("canvas"),
          element("span", { textContent: figure.name }),
          element("i"),
        ),
      ),
    );
  FIGURES.forEach((figure, i) => {
    const tile = all.children[i];
    tile.className = `tile${i === current ? " now" : ""}`;
    tile.lastChild.textContent =
      (edited[figure.key] ? "changed" : "") + (notes[figure.key] ? " *" : "");
    const lines = JSON.stringify(linesOf(figure));
    if (tile.dataset.lines === lines) return;
    tile.dataset.lines = lines;
    drawTile(tile.firstChild, figure, 100);
  });
}

function goTo(index) {
  current = (index + FIGURES.length) % FIGURES.length;
  show();
  scrollTo(0, 0);
}

$("prev").onclick = () => toEditor(current - 1);
$("next").onclick = () => toEditor(current + 1);
$("outs").onchange = $("diff").onchange = $("whole").onchange = $("words").onchange = show;
$("undo").onclick = () => {
  delete edited[FIGURES[current].key];
  show();
};
$("note").oninput = (event) => {
  const { key } = FIGURES[current];
  notes[key] = event.target.value.trim();
  if (!notes[key]) delete notes[key];
  showTiles();
  keep();
};
$("save").onclick = () => {
  const text = `${JSON.stringify(saved(), null, 2)}\n`;
  download(new Blob([text], { type: "application/json" }), "figures.json");
};
$("load").onclick = () => $("file").click();
$("file").onchange = async (event) => {
  const [file] = event.target.files;
  const before = saved();
  try {
    open(JSON.parse(await file.text()));
  } catch {
    open(before);
    alert("This is not a file that the editor saved.");
  }
  event.target.value = "";
  if ($("show").hidden) show();
  else showGallery();
};
onkeydown = (event) => {
  if (
    event.target.matches("input:not([type=checkbox])") ||
    event.ctrlKey ||
    event.altKey ||
    event.metaKey
  )
    return;
  if (!$("show").hidden) {
    if (event.key === "Escape") toEditor(current);
    return;
  }
  if (event.key === "h") $("outs").click();
  if (event.key === "ArrowLeft") goTo(current - 1);
  if (event.key === "ArrowRight") goTo(current + 1);
};
onresize = () => {
  clearTimeout(onresize.timer);
  onresize.timer = setTimeout(() => ($("show").hidden ? show() : showGallery()), 150);
};

recall();
show();
fontLoaded().then(() => ($("show").hidden ? show() : showGallery()));
