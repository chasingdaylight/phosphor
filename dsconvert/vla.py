"""Read a Digistar II ASCII model (.vla) into dots and strokes.

Coordinates are
returned right-handed in light-years, as RIGHT files store them.
"""

LIGHT_YEAR = 9.460528404879359e15  # meters, as a Digistar II has it

KEYS = (
    ('int', 'intensity'), ('para', 'parametric'), ('cont', 'filecontent'),
    ('type', 'filetype'), ('depth', 'depthcue'), ('default', 'defaultdraw'),
    ('coo', 'coordsys'), ('aut', 'author'), ('site', 'site'),
    ('id', 'library_id'), ('com', 'comment'),
)


class Model:
    """A model: header values, dots and strokes.

    A point is (x, y, z, brightness).  deltas, when the model is
    parametric, holds one (dx, dy, dz, dbrightness) per point, in the
    order dots then strokes.
    """

    def __init__(self):
        self.header = {}
        self.comments = []
        self.dots = []
        self.strokes = []
        self.dot_deltas = []
        self.stroke_deltas = []
        self.warnings = []

    @property
    def parametric(self):
        value = self.header.get('parametric', '').lower()
        return 'n' not in value and 'p' in value

    @property
    def frame(self):
        """stellar, galactic, obstinate or precess (defaultdraw)."""
        value = self.header.get('defaultdraw', 's').lower()
        for prefix, name in (('gal', 'galactic'), ('obst', 'obstinate'),
                             ('pr', 'precess')):
            if prefix in value:
                return name
        return 'stellar'


def _key(word):
    word = word.lower()
    for prefix, name in KEYS:
        if prefix in word:
            return name
    return None


def _convert(model, values):
    """One record's numbers as right-handed light-years."""
    x, y, z = values[:3]
    b = values[3] if len(values) > 3 else 1.0
    if 'l' in model.header.get('coordsys', 'r').lower():
        x, y, z = x / LIGHT_YEAR, z / LIGHT_YEAR, y / LIGHT_YEAR
    return (x, y, z, b)


def read(path):
    """Parse the file at path into a Model.  Bad lines become warnings."""
    model = Model()
    records = []
    in_header = True
    with open(path, 'rb') as handle:
        text = handle.read().decode('latin-1')
    for number, line in enumerate(text.replace('\r', '').split('\n'), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith(';'):
            continue
        if in_header and stripped[:3].lower() == 'set':
            parts = stripped.split(None, 2)
            key = _key(parts[1]) if len(parts) > 1 else None
            value = parts[2].strip() if len(parts) > 2 else ''
            if key == 'comment':
                model.comments.append(value)
            elif key:
                model.header[key] = value
            continue
        in_header = False
        fields = stripped.split()
        code = 'D'
        if fields[0][0].upper() in 'PLDV' and len(fields[0]) == 1:
            code = fields[0].upper()
            fields = fields[1:]
        try:
            values = [float(field) for field in fields[:4]]
        except ValueError:
            model.warnings.append('line %d: bad number' % number)
            continue
        if len(values) < 3:
            model.warnings.append('line %d: fewer than 3 numbers' % number)
            continue
        records.append((code, values))
    _assemble(model, records)
    return model


def _assemble(model, records):
    """Turn records into dots and strokes, pairing deltas if parametric."""
    if model.parametric:
        if len(records) % 2:
            model.warnings.append('parametric with an odd vector count')
            records = records[:-1]
        pairs = [(records[i][0], records[i][1], records[i + 1][1])
                 for i in range(0, len(records), 2)]
    else:
        pairs = [(code, values, None) for code, values in records]
    stroke = None
    stroke_delta = None
    for code, values, delta in pairs:
        point = _convert(model, values)
        shift = _convert(model, delta) if delta else None
        if code in 'DV':
            model.dots.append(point)
            model.dot_deltas.append(shift)
            continue
        if code == 'P' or stroke is None:
            stroke, stroke_delta = [], []
            model.strokes.append(stroke)
            model.stroke_deltas.append(stroke_delta)
        stroke.append(point)
        stroke_delta.append(shift)
    # A move's own brightness is not drawn: give it the next line's.
    kept, kept_deltas = [], []
    for stroke, deltas in zip(model.strokes, model.stroke_deltas):
        if len(stroke) < 2:
            continue
        x, y, z, _ = stroke[0]
        stroke[0] = (x, y, z, stroke[1][3])
        kept.append(stroke)
        kept_deltas.append(deltas)
    model.strokes, model.stroke_deltas = kept, kept_deltas
