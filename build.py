# Assemble app.html + bibliothèques (node_modules) en un seul fichier autonome : dist/Atelier PDF.html
import re, pathlib
src = pathlib.Path('app.html').read_text(encoding='utf-8')
def rep(m):
    code = pathlib.Path('node_modules/' + m.group(1)).read_text(encoding='utf-8')
    assert '</script' not in code.lower()
    return '<script>' + code + '\n</script>'
out = re.sub(r'<!--LIB:([^>]+)-->', rep, src)
pathlib.Path('dist').mkdir(exist_ok=True)
pathlib.Path('dist/Atelier PDF.html').write_text(out, encoding='utf-8')
print('OK :', round(len(out) / 1e6, 1), 'Mo')
