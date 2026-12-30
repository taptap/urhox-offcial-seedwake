"""Rebuild assets/Fonts/SeedwakeSerif.ttf after the text tables gained new characters.

pip install fonttools
python tools/serif.py "NotoSerifSC[wght].ttf"

The source is the variable font from github.com/google/fonts, ofl/notoserifsc (OFL 1.1).
The result is one static weight with only the characters the game can show.
"""
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

from check_text import SERIF, characters

LATIN = {chr(c) for c in (*range(0x20, 0x7f), *range(0xa0, 0x180))} | set('–—‘’“”…·×°←→↑↓')

font = instantiateVariableFont(TTFont(Path(sys.argv[1])), {'wght': 600})
options = subset.Options(layout_features=['kern', 'palt', 'vert'], hinting=False, notdef_outline=True, name_IDs=[0, 13, 14])
cut = subset.Subsetter(options)
cut.populate(text=''.join(LATIN | characters()))
cut.subset(font)
for number, value in ((1, 'SeedwakeSerif'), (2, 'Regular'), (3, 'SeedwakeSerif'), (4, 'SeedwakeSerif'), (6, 'SeedwakeSerif')):
    font['name'].setName(value, number, 3, 1, 0x409)
font.save(SERIF)
print({'characters': len(font.getBestCmap()), 'bytes': SERIF.stat().st_size})
