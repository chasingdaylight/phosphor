"""Where the star table is from, and how it is fetched and read."""
import csv
import gzip
import itertools
import sys
import urllib.parse
import urllib.request
from pathlib import Path

# The tables that were typed in or written by hand.
TABLES = Path(__file__).parents[2] / "src" / "data" / "star_table"
# Mirrors of VizieR, asked in this order.
SERVERS = ("https://vizier.cds.unistra.fr", "https://vizier.cfa.harvard.edu",
           "https://vizier.idia.ac.za")

# File: catalog, and its columns.
CATALOGS = {
    "bright": ("V/50/catalog", "HR,HD"),
    "sao": ("I/131A/sao", "SAO,delFlag,HD,GC,Vmag,SpType,RA2000,pmRA2000,"
            "DE2000,pmDE2000"),
    "draper": ("III/135A/catalog", "HD,_RA.icrs,_DE.icrs,Ptm,SpT"),
    "velocities": ("III/21/gcrv", "HD,RV,q_RV"),
    "boss": ("I/113A/catalog", "GC,HD,pmRA,pmDE,_RA.icrs,_DE.icrs"),
}
# Only to measure the table against (errors.py). ESA allows no commercial use,
# so they stay in the cache: none of their values may go into the table.
YARDSTICKS = {
    "hipparcos": ("I/239/hip_main", "HIP,HD,Vmag"),
    "hipparcos-new": ("I/311/hip2", "HIP,RArad,DErad,Plx,e_Plx,pmRA,pmDE"),
}

# A file without columns for a query: fixed places in each line.
PARALLAXES = "ftp/cats/I/10/catalog.dat"
# How a packed file begins.
PACKED = b"\x1f\x8b"

WIKIDATA = "https://query.wikidata.org/sparql"
# What a star is called in a catalog.
IN_CATALOG = "?{0} p:P528 ?{1}s. ?{1}s pq:P972 wd:{2}; ps:P528 ?{1}. "
NUMBERS = ("OPTIONAL {" + IN_CATALOG.format("star", "hr", "Q499138")
           + "} OPTIONAL {" + IN_CATALOG.format("star", "hd", "Q111130")
           + "}")
BAYER = "Q105616"
FLAMSTEED = "Q111116"
# A double star has a name, its parts the numbers.
PARTS = ("{ ?star wdt:P361 ?whole } UNION { ?whole wdt:P527 ?star } "
         + NUMBERS)
# File: what is asked of Wikidata, for the numbers of each star.
QUESTIONS = {
    "bayer": IN_CATALOG.format("star", "value", BAYER) + NUMBERS,
    "bayer-parts": IN_CATALOG.format("whole", "value", BAYER) + PARTS,
    "flamsteed": IN_CATALOG.format("star", "value", FLAMSTEED) + NUMBERS,
    "flamsteed-parts": (IN_CATALOG.format("whole", "value", FLAMSTEED)
                        + PARTS),
    "type": (IN_CATALOG.format("star", "hr", "Q499138")
             + "?star wdt:P215 ?value. OPTIONAL {"
             + IN_CATALOG.format("star", "hd", "Q111130") + "}"),
}


def ask(address, query):
    address = f"{address}?{urllib.parse.urlencode(query)}"
    request = urllib.request.Request(
        address, headers={"Accept": "text/csv, */*",
                          "User-Agent": "star_table.py"})
    with urllib.request.urlopen(request, timeout=600) as it:
        return it.read()


def lines_of(file, path, query, start):
    """The lines of a file of VizieR, which begins so; asked for once."""
    # Some servers have a file as it is, others packed.
    kinds = ("",) if query else ("", ".gz")
    for server, kind in itertools.product(SERVERS, kinds):
        if file.exists():
            break
        try:
            data = ask(f"{server}/{path}{kind}", query)
        except OSError as error:
            print(f"{server}: {error}")
            continue
        if data.startswith(PACKED):
            data = gzip.decompress(data)
        if data.startswith(start):
            file.write_bytes(data)
    if not file.exists():
        sys.exit(f"{file.name}: no server answered with a table")
    return file.read_text("latin-1").splitlines()


def fetch(cache, name):
    """The rows of a catalog as dicts."""
    source, columns = (CATALOGS | YARDSTICKS)[name]
    query = {"-source": source, "-out": columns, "-out.max": "unlimited"}
    lines = lines_of(cache / f"{name}.tsv", "viz-bin/asu-tsv", query, b"#")
    lines = [line for line in lines if line.strip()]
    lines = [line.split("\t") for line in lines if line[0] != "#"]
    # The names, the units if any has one, a line of dashes.
    first = next(i for i, line in enumerate(lines)
                 if set(line[0]) == {"-"}) + 1
    return [dict(zip(lines[0], map(str.strip, line)))
            for line in lines[first:]]


def answered(cache, name, question):
    """What Wikidata answers, as dicts; asked once."""
    file = cache / f"wikidata-{name}.csv"
    if not file.exists():
        file.write_bytes(ask(WIKIDATA, {"query": question}))
    with open(file, encoding="utf-8", newline="") as rows:
        return list(csv.DictReader(rows))


def rows_of(path):
    """Yields the lines of a table, by column, without its comments."""
    with open(path, encoding="utf-8") as file:
        yield from csv.DictReader(it for it in file if it[0] != "#")
