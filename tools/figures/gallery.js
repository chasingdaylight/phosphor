// All figures as they are now, large.

const CAPTION = 34;
const GAP = 10;
/** Pixels; browsers make no larger pictures. */
const WIDEST = 16000;

function toEditor(index) {
  $("show").hidden = true;
  $("edit").hidden = false;
  $("gallery").textContent = "Gallery";
  goTo(index);
}

function showGallery() {
  $("edit").hidden = true;
  $("show").hidden = false;
  $("gallery").textContent = "Editor";
  const size = Number($("large").value);
  const all = $("figures");
  if (!all.children.length)
    all.append(
      ...FIGURES.map((figure, i) =>
        element(
          "button",
          { className: "finished", onclick: () => toEditor(i) },
          element("canvas"),
          element("span", { textContent: titleOf(figure) }),
        ),
      ),
    );
  all.style.setProperty("--size", `${size}px`);
  FIGURES.forEach((figure, i) => drawFinished(all.children[i].firstChild, figure, size));
}

/** All of the gallery in one picture. */
function savePicture() {
  const drawings = [...$("figures").querySelectorAll("canvas")];
  const size = drawings[0].width;
  const ratio = window.devicePixelRatio || 1;
  const wide = size + GAP * ratio;
  const high = wide + CAPTION * ratio;
  const columns = Math.min(
    Math.floor(WIDEST / wide),
    Math.ceil(Math.sqrt((FIGURES.length * high) / wide)),
  );
  const rows = Math.ceil(FIGURES.length / columns);
  const canvas = element("canvas", { width: columns * wide, height: rows * high });
  // Smaller, if it would be too high.
  const scale = Math.min(1, WIDEST / canvas.height);
  canvas.width *= scale;
  canvas.height *= scale;
  const g = canvas.getContext("2d");
  g.scale(scale, scale);
  g.fillStyle = "#0a0d14";
  g.fillRect(0, 0, columns * wide, rows * high);
  g.fillStyle = "#e6eaf2";
  g.font = `600 ${16 * ratio}px ${FONT}`;
  drawings.forEach((it, i) => {
    const x = (i % columns) * wide;
    const y = Math.floor(i / columns) * high;
    g.drawImage(it, x, y);
    g.fillText(titleOf(FIGURES[i]), x + 6 * ratio, y + size + 22 * ratio, size - 12 * ratio);
  });
  canvas.toBlob((it) => download(it, "figures.png"));
}

$("gallery").onclick = () => ($("show").hidden ? showGallery() : toEditor(current));
$("large").oninput = $("faint").oninput = () => {
  clearTimeout(showGallery.timer);
  showGallery.timer = setTimeout(showGallery, 60);
};
$("picture").onclick = savePicture;
