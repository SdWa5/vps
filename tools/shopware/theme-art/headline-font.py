"""Makes the headline font of SdWa5Theme from Londrina Solid Black, see headline-font.sh."""

import sys

from fontTools import subset
from fontTools.ttLib import TTFont

source, target = sys.argv[1:]
# Without a new timestamp a second run writes the same file.
font = TTFont(source, recalcTimestamp=False)

# ! reads as an I between capitals, × is an empty box in the original, § and ¦ are blank.
# The browser takes these four from the next font of the list.
left_out = {ord(char) for char in "!×§¦"}
latin = {*range(0x20, 0x7F), *range(0xA0, 0x180)} - left_out
punctuation = {ord(char) for char in "–—‘’‚“”„•…€™"}

options = subset.Options()
options.layout_features = ["kern", "liga", "mark", "ccmp"]
options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
subsetter = subset.Subsetter(options)
subsetter.populate(unicodes=latin | punctuation)
subsetter.subset(font)

for record in font["name"].names:
    if record.nameID in (1, 4):
        record.string = "SdWa5 Headline"
    elif record.nameID in (3, 6):
        record.string = "SdWa5Headline-Regular"

font.flavor = "woff2"
font.save(target)

missing = [char for char in "ÄÖÜäöüß€–„“" if ord(char) not in TTFont(target).getBestCmap()]
if missing:
    sys.exit(f"characters missing in {target}: {' '.join(missing)}")
