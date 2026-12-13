# How the logo drawings are made

Each mark starts as centre lines placed by hand (`sketch.py`, and `small.py` for the simplified
small sizes). `gen.py` turns a centre line into a brush stroke: wider on downstrokes, tapered where
the pen lands and lifts, with a slight waver. The same centre line drives the drawing animation,
a mask that follows the pen.

- `python3 sketch.py` and `python3 small.py` redraw the strokes (`strokes*.json`) and render
  check sheets with Quick Look (`qlmanage`), so the drawings can be looked at as pictures.
- `python3 build.py` writes the canvas boards into `../project/`.
- `python3 name.py` writes the name in the same hand (letters placed by hand in the mark's units,
  the same pen) and a check sheet.
- `python3 brand.py` writes `../../brand/`: the name and mark together, the Notion greys and the
  social picture. `icon.py` writes the app icon and `swift_paths.py` the mark's paths for the app.
