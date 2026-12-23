"""Localizations.txt -> <lang>.lproj/Localizable.strings"""
import pathlib, sys
rows = [l.split('|') for l in pathlib.Path('Localizations.txt').read_text('utf-8').splitlines() if l]
keys, out = rows[0][1:], pathlib.Path(sys.argv[1])
for lang, *values in rows[1:]:
    assert len(values) == len(keys) and all(values), f'{lang}: {len(values)} αντί για {len(keys)}'
    folder = out / f'{lang}.lproj'
    folder.mkdir(parents=True, exist_ok=True)
    text = ''.join('"%s" = "%s";\n' % (k, v.replace('\\', '\\\\').replace('"', '\\"')) for k, v in zip(keys, values))
    (folder / 'Localizable.strings').write_text(text, 'utf-8')
