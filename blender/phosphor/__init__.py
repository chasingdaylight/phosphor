"""Phosphor in Blender: Digistar II models and shows, a render engine
that draws with the beam of a vector projector, and the audience's view.
"""

from . import engine, models, panel, settings, shows, theater

PARTS = (settings, engine, models, shows, theater, panel)


def register():
    for part in PARTS:
        part.register()


def unregister():
    for part in reversed(PARTS):
        part.unregister()
