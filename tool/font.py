"""Centres Anek Devanagari in its line. The original sits about 0.13 em too high beside icons.

Usage: python3 tool/font.py <original AnekDevanagari[wdth,wght].ttf from Google Fonts>
Only the line metrics change. The licence (OFL) allows this and reserves no font name.
"""
import sys
from fontTools.ttLib import TTFont

font = TTFont(sys.argv[1])
hhea, os2 = font["hhea"], font["OS/2"]
total = hhea.ascent - hhea.descent
ascent = (total + 1160) // 2
hhea.ascent = os2.sTypoAscender = os2.usWinAscent = ascent
hhea.descent = os2.sTypoDescender = ascent - total
os2.usWinDescent = total - ascent
if "MVAR" in font:
    del font["MVAR"]
font.save("assets/fonts/AnekDevanagari.ttf")
