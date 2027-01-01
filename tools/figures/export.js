// A page of its own with the finished figures, to look at and to share.
// `page` in src/figure_pages/viewer.zig makes the same page of the first set.

function exportPage() {
  const values = {
    SKY,
    LABELS,
    LANGUAGES,
    NAMES,
    BORDERS,
    FIGURES: FIGURES.map((it) => ({
      key: it.key,
      name: it.name,
      english: it.english,
      asterism: it.asterism,
      lines: linesOf(it),
    })),
  };
  const data = Object.entries(values)
    .map(([name, it]) => `const ${name} = ${JSON.stringify(it).replaceAll("<", "\\u003c")};`)
    .join("\n");
  const page = VIEWER.replace("/* data */", () => data);
  download(new Blob([page], { type: "text/html" }), "constellations.html");
}

$("export").onclick = exportPage;
