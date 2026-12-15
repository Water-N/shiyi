"""Build the tiny, renamed SIL-OFL font used only by the approved startup artwork.

The resulting font and license are checked in; normal iOS builds need no fontTools.
"""
from pathlib import Path
import hashlib
import json
import shutil
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.validation/python'))
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
import fontTools

COMMIT = '2e61f4355afd22b801791b0df176065082423b87'
SHA256 = '050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9'
BASE = f'https://raw.githubusercontent.com/google/fonts/{COMMIT}/ofl/notoserifsc/'
CACHE = ROOT / '.validation/launch-font-source'
TEXT = '食宜每一餐，刚好适合你把日常慢慢吃好。SHIYI '


def main():
    CACHE.mkdir(exist_ok=True)
    for name, remote in [('NotoSerifSC.ttf', 'NotoSerifSC%5Bwght%5D.ttf'), ('OFL.txt', 'OFL.txt')]:
        path = CACHE / name
        if not path.exists():
            request = urllib.request.Request(BASE + remote, headers={'User-Agent': 'ShiyiLaunchAssets/0.4.4'})
            with urllib.request.urlopen(request, timeout=45) as response:
                path.write_bytes(response.read())
    assert hashlib.sha256((CACHE / 'NotoSerifSC.ttf').read_bytes()).hexdigest() == SHA256
    font = TTFont(CACHE / 'NotoSerifSC.ttf')
    options = subset.Options()
    options.name_IDs = ['*']
    options.name_languages = ['*']
    reducer = subset.Subsetter(options=options)
    reducer.populate(text=TEXT)
    reducer.subset(font)
    font = instantiateVariableFont(font, {'wght': 300}, inplace=True)
    names = {1: 'Shiyi Launch Serif', 2: 'Light', 3: 'ShiyiLaunchSerif-Light-1',
             4: 'Shiyi Launch Serif Light', 6: 'ShiyiLaunchSerif-Light',
             16: 'Shiyi Launch Serif', 17: 'Light'}
    for record in font['name'].names:
        if record.nameID in names:
            record.string = names[record.nameID].encode(record.getEncoding())
    output = ROOT / 'Shiyi/ShiyiLaunchSerif-Light.ttf'
    font.save(output)
    saved = TTFont(output)
    assert set(map(ord, TEXT)).issubset(saved.getBestCmap())
    assert saved['name'].getDebugName(6) == 'ShiyiLaunchSerif-Light'
    assert 'fvar' not in saved
    shutil.copy2(CACHE / 'OFL.txt', ROOT / 'Shiyi/LaunchFont-OFL.txt')
    report = dict(source=BASE, source_sha256=SHA256, source_commit=COMMIT,
                  fonttools=fontTools.__version__, weight=300, glyph_text=TEXT,
                  output=output.name, bytes=output.stat().st_size,
                  sha256=hashlib.sha256(output.read_bytes()).hexdigest())
    (ROOT / '.validation/launch-font-verification.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False))


if __name__ == '__main__':
    main()
