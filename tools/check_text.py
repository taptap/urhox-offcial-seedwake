"""Compare the language tables in scripts/Game/Text and the ids the game asks for."""
from pathlib import Path
import re
import struct

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'scripts/Game'
SERIF = ROOT / 'assets/Fonts/SeedwakeSerif.ttf'
TOKEN = re.compile(r'\s+|--[^\n]*|"((?:\\.|[^"\\])*)"|([A-Za-z_]\w*)|([{}=,])')
CJK = re.compile(r'[\u4e00-\u9fff]')


def table(path):
    """The files are plain nested tables of strings, so a tiny reader is enough."""
    text = path.read_text('utf8')
    at = text.index('return {') + len('return ')
    tokens = []
    while at < len(text):
        m = TOKEN.match(text, at)
        if not m:
            raise ValueError(f'{path.name}: unexpected {text[at:at + 20]!r}')
        at = m.end()
        if m[1] is not None:
            tokens.append(('text', m[1].replace('\\n', '\n').replace('\\"', '"')))
        elif m[2]:
            tokens.append(('name', m[2]))
        elif m[3]:
            tokens.append((m[3], None))
    out, stack = {}, [['', 0]]
    i = 1
    while stack:
        kind, value = tokens[i]
        if kind == '}':
            stack.pop()
        elif kind != ',':
            prefix = stack[-1][0]
            if kind == 'name' and tokens[i + 1][0] == '=':
                key, i = value, i + 2
                kind, value = tokens[i]
            else:
                stack[-1][1] += 1
                key = str(stack[-1][1])
            if kind == '{':
                stack.append([prefix + key + '.', 0])
            elif prefix + key in out:
                raise ValueError(f'{path.name}: {prefix}{key} appears twice')
            else:
                out[prefix + key] = value
        i += 1
    return out


def characters():
    """Everything the game can write."""
    return {c for path in (GAME / 'Text').glob('*.lua') for line in table(path).values() for c in line if c > ' '}


def drawable(path):
    """Characters of a TrueType font, read from its Unicode cmap."""
    data = path.read_bytes()
    tables = {data[at:at + 4]: struct.unpack('>L', data[at + 8:at + 12])[0]
              for at in range(12, 12 + 16 * struct.unpack('>H', data[4:6])[0], 16)}
    base = tables[b'cmap']
    found = set()
    for i in range(struct.unpack('>H', data[base + 2:base + 4])[0]):
        at = base + struct.unpack('>L', data[base + 8 + 8 * i:base + 12 + 8 * i])[0]
        kind = struct.unpack('>H', data[at:at + 2])[0]
        if kind == 4:
            size = struct.unpack('>H', data[at + 6:at + 8])[0]
            last = struct.unpack(f'>{size // 2}H', data[at + 14:at + 14 + size])
            first = struct.unpack(f'>{size // 2}H', data[at + 16 + size:at + 16 + 2 * size])
            spans = zip(first, last)
        elif kind == 12:
            count = struct.unpack('>L', data[at + 12:at + 16])[0]
            spans = (struct.unpack('>2L', data[at + 16 + 12 * k:at + 24 + 12 * k]) for k in range(count))
        else:
            continue
        found.update(c for a, b in spans for c in range(a, b + 1) if c != 0xffff)
    return {chr(c) for c in found}


def blanks(line):
    return re.findall(r'%[-\d.]*[a-z]', line)


def check():
    tables = {p.stem: table(p) for p in sorted((GAME / 'Text').glob('*.lua'))}
    source = tables['zh']
    actions = set(re.findall(r'\{"(\w+)",KEY_', (GAME / 'Keys.lua').read_text('utf8')))
    actions |= {'move', 'look', 'aim', 'fire', 'wheel', 'slots', 'calls', 'release'}
    problems = []
    for name, lines in tables.items():
        for key in sorted(source.keys() ^ lines.keys()):
            problems.append(f'{key} is only in {"zh" if key in source else name}')
        for key, line in lines.items():
            if key in source and blanks(line) != blanks(source[key]):
                problems.append(f'{name} {key}: blanks {blanks(line)}, zh has {blanks(source[key])}')
            problems += [f'{name} {key}: unknown action {{{a}}}' for a in re.findall(r'\{(\w+)\}', line) if a not in actions]
        if name != 'zh':
            problems += [f'{name} {key} is not translated' for key, line in lines.items()
                         if CJK.search(line) and not key.startswith('settings.lang_')]
    used, groups = 0, {key.split('.')[0] for key in source}
    for path in sorted(GAME.rglob('*.lua')):
        if path.parent.name == 'Text':
            continue
        code = re.sub(r'--[^\n]*', '', path.read_text('utf8'))
        for m in re.finditer(r'"((?:\\.|[^"\\\n])*)"', code):
            line = code.count('\n', 0, m.start()) + 1
            if CJK.search(m[1]):
                problems.append(f'{path.relative_to(ROOT).as_posix()}:{line} has player text outside Game/Text')
            elif re.fullmatch(r'[a-z]\w*(\.\w+)+', m[1]) and not m[1].endswith('.json') and m[1].split('.')[0] in groups:
                used += 1
                # The code may append a number or a value to the last word.
                if not any(key.startswith(m[1]) for key in source):
                    problems.append(f'{path.relative_to(ROOT).as_posix()}:{line} asks for {m[1]}')
    # The engine draws an empty box for a character its font lacks.
    lacking = ''.join(sorted(characters() - drawable(SERIF)))
    if lacking:
        problems.append(f'{SERIF.name} lacks {lacking}. Rebuild it with tools/serif.py.')
    if problems:
        raise ValueError('Text tables:\n' + '\n'.join(problems[:40]))
    return dict(languages=sorted(tables), lines=len(source), direct_uses=used)


if __name__ == '__main__':
    print(check())
