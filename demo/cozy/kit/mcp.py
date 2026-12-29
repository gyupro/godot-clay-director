"""Films of demo/cozy for an agent, over MCP (stdio): it sends a scene or a change and gets the picture back in the same answer. License:
AGPL-3.0-or-later (godot_clay).
   python demo/cozy/kit/mcp.py [--film NAME] [--warm]
   claude mcp add godot-clay -- python <this folder>/demo/cozy/kit/mcp.py
--film   which film when the agent names none (default "sketch"): demo/cozy/<film>/film.gd
--warm   opens Godot at the start and not with the first picture
The way of working is that of CozyClay 4.0's scene tools (AGPL-3.0-or-later): one call saves, checks, draws and answers. The words of a scene are in
guide.txt and sketch.gd.
It has a Godot of its own that stays open (addons/godot_clay/cli/stay.gd) and speaks to it through files, without a shell in between; it waits in the line
for the graphics card."""
import base64, json, os, re, subprocess, sys, threading, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from mcp_godot import Godot, ROOT, HOME

HEAD = 'extends "res://demo/cozy/kit/sketch.gd"\nfunc scene() -> void:\n'
SKIP = HEAD.count('\n')
GUIDE = (Path(__file__).parent / 'guide.txt').read_text(encoding='utf-8').strip()
FRAMES = {'type': 'array', 'items': {'type': 'integer', 'minimum': 0}, 'minItems': 1, 'maxItems': 12,
        'description': 'Frames to see, side by side in one picture.'}
FILM = {'type': 'string', 'pattern': '^[a-z0-9_]{1,60}$', 'description': 'Name of the film. Leave it out to stay with the present one.'}
def tool(name, text, props, need=()):
    return {'name': 'clay_' + name, 'description': text, 'inputSchema': {'type': 'object', 'properties': props, 'required': list(need),
            'additionalProperties': False}}
TOOLS = [
    tool('write', 'Write a new scene, or a whole new version of it. Answers with the picture of the frames you name.\n' + GUIDE,
            {'source': {'type': 'string'}, 'frames': FRAMES, 'film': FILM}, ['source', 'frames']),
    tool('edit', 'Change parts of the scene: edits [[find, replacement], ..], find being the shortest text that is there once. Send every correction you '
            'see together. Answers with the picture.',
         {'edits': {'type': 'array', 'minItems': 1, 'items': {'type': 'array', 'items': {'type': 'string'}, 'minItems': 2, 'maxItems': 2}},
                 'frames': FRAMES, 'film': FILM}, ['edits', 'frames']),
    tool('look', 'A picture without a change. cam [x,y,z, tx,ty,tz, mm] looks from a place of your own.', {'frames': FRAMES, 'cam': {'type': 'array',
            'items': {'type': 'number'}, 'minItems': 6, 'maxItems': 7}, 'film': FILM}, ['frames']),
    tool('read', 'The source of the scene as it is.', {'film': FILM}),
    tool('words', 'What else can be said: "set" (every piece of a set), "film" (cast, moves, cameras), "essentials", "skills", "channels", "objects", '
            '"goals", "anchors" (movement; name: one skill).',
         {'topic': {'type': 'string'}, 'name': {'type': 'string'}}, ['topic'])]

class Refused(Exception): pass

def tabbed(source):
    """Blocks set in with spaces become tabs: Godot takes no mixture."""
    rows = source.replace('\r\n', '\n').strip('\n').split('\n')
    steps = [len(r) - len(r.lstrip(' ')) for r in rows if r.startswith(' ') and r.strip()]
    if not steps: return '\n'.join(rows)
    step = min(steps); out = []
    for r in rows: n = len(r) - len(r.lstrip(' ')); out.append('\t' * (n // step) + ' ' * (n % step) + r[n:])
    return '\n'.join(out)
def whole(body): return HEAD + '\n'.join('\t' + r if r.strip() else '' for r in tabbed(body).split('\n')) + '\n'
def body_of(text): return '\n'.join(r[1:] if r.startswith('\t') else r for r in text[len(HEAD):].rstrip('\n').split('\n')) if text.startswith(HEAD) else text

class Films:
    def __init__(self, film, warm): self.film = film; self.godot = Godot(warm)
    def file(self, args): self.film = args.get('film') or self.film; return HOME / self.film / 'film.gd'
    def read(self, args):
        f = self.file(args)
        if not f.is_file(): raise Refused(f'There is no film "{self.film}" yet: clay_write makes it.')
        return f.read_text(encoding='utf-8').replace('\r\n', '\n')
    def save(self, f, text):
        f.parent.mkdir(parents=True, exist_ok=True); new = f.with_suffix('.new'); new.write_text(text, encoding='utf-8', newline='\n'); os.replace(new, f)

    def write(self, args):
        f = self.file(args); source = args['source']
        if f.is_file() and not f.read_text(encoding='utf-8').startswith(HEAD):
            raise Refused(f'The film "{self.film}" was written by hand. Take another name for yours.')
        self.save(f, source if re.search(r'^extends\b', source, re.M) else whole(source)); return self.picture(args)
    def edit(self, args):
        text = self.read(args); own = text.startswith(HEAD); body = body_of(text); wrong = []
        for i, (find, new) in enumerate(args['edits']):
            find, new = find.replace('\r\n', '\n'), new.replace('\r\n', '\n'); n = body.count(find) if find else 0
            if n != 1: wrong.append(f'{i + 1}: {"is not there" if n == 0 else f"is there {n} times"}: {find[:80]!r}')
            else: body = body.replace(find, new)
        if wrong: raise Refused('Nothing was changed. Edit ' + '; '.join(wrong) + '. Send all edits again with these put right.')
        self.save(self.file(args), whole(body) if own else body); return self.picture(args)
    def look(self, args): self.read(args); return self.picture(args)
    def words(self, args):
        topic = args['topic']
        if topic in ('set', 'film'):
            text = (HOME / 'kit/README.md').read_text(encoding='utf-8'); a, z = ('### The set', '### People') if topic == 'set' else ('### People', '## ')
            i = text.index(a); j = text.find('\n' + z, i + 5)
            return [{'type': 'text', 'text': text[i:j if j > 0 else None].strip()}]
        code, said = self.godot.job(['mode=words', 'topic=' + topic] + (['name=' + args['name']] if args.get('name') else []))
        return [{'type': 'text', 'text': said.strip()[:12000]}]

    def picture(self, args):
        jpg = self.godot.room / 'sheet.jpg'; jpg.unlink(missing_ok=True)
        cam = ['cam=' + ','.join(map(str, args['cam']))] if args.get('cam') else []
        code, said = self.godot.job(['film=' + self.film, 'mode=draw', 'tell=1', 'frames=' + ','.join(map(str, args['frames'])), 'size=640x360',
                'one=' + jpg.as_posix(), *cam])
        told = self.brief(said)
        if code or not jpg.is_file(): raise Refused('Saved, but it cannot be drawn. Mend it with clay_edit.\n' + (told or said[-1500:]))
        return [{'type': 'text', 'text': told or 'ok'}, {'type': 'image', 'data': base64.b64encode(jpg.read_bytes()).decode(), 'mimeType': 'image/jpeg'}]
    def brief(self, said):
        """Of all that Godot says only what the agent has to know: faults with the line they are in, and warnings, alike ones once."""
        rows = (HOME / self.film / 'film.gd').read_text(encoding='utf-8').splitlines(); own = rows[0] == HEAD.split('\n')[0]; out = []; alike = {}; last = ''
        for r in said.splitlines():
            r = r.strip(); at = re.search(r'%s/film\.gd:(\d+)' % re.escape(self.film), r)
            if at and last:
                n = int(at[1]); out.append(f'line {n - SKIP if own else n}: {last}' + (f'   `{rows[n - 1].strip()[:140]}`' if 0 < n <= len(rows) else ''))
                last = ''
            elif re.match(r'(SCRIPT |USER )?ERROR:', r): last = re.sub(r'^(SCRIPT |USER )?ERROR: (Parse Error: )?', '', r)
            elif r.startswith(('! ', 'film: ')):
                kind = re.sub(r'-?\d+(\.\d+)?', '#', r); alike[kind] = alike.get(kind, 0) + 1
                if alike[kind] == 1: out.append(r[:300])
        out += [f'(and {n - 1} more like: {k[:60]})' for k, n in alike.items() if n > 1]
        return '\n'.join(dict.fromkeys(out))[:3000]

def check(tool_of, args):
    s = tool_of['inputSchema']; kinds = {'string': str, 'array': list}
    for k in s['required']:
        if k not in args: raise Refused('Missing argument: ' + k)
    for k, v in args.items():
        p = s['properties'].get(k)
        if p is None: raise Refused('Unknown argument: ' + k)
        if not isinstance(v, kinds[p['type']]): raise Refused(f'{k} must be a {p["type"]}')
        if 'pattern' in p and not re.match(p['pattern'], v): raise Refused(f'{k} must match {p["pattern"]}')
        if p['type'] == 'array' and not p.get('minItems', 0) <= len(v) <= p.get('maxItems', 1000):
            raise Refused(f'{k}: {p["minItems"]} to {p.get("maxItems", "any")} entries')
        want = p.get('items', {}).get('type')
        if want in ('integer', 'number') and not all(type(x) is int or want == 'number' and type(x) is float for x in v): raise Refused(f'{k} takes numbers')
    if not all(len(e) == 2 and all(isinstance(x, str) for x in e) for e in args.get('edits', []) if isinstance(e, list)) or not all(isinstance(e,
            list) for e in args.get('edits', [])):
        raise Refused('edits is [[find, replacement], ..]')

def main():
    argv = sys.argv[1:]; film = argv[argv.index('--film') + 1] if '--film' in argv else 'sketch'
    if not re.match(FILM['pattern'], film): sys.exit('--film: small letters, digits and _')
    films = Films(film, '--warm' in argv); out = sys.stdout.buffer
    def say(**m): out.write(json.dumps({'jsonrpc': '2.0', **m}).encode() + b'\n'); out.flush()
    def call(p):
        name, args = p.get('name', ''), p.get('arguments') or {}; one = next((t for t in TOOLS if t['name'] == name), None)
        try:
            if one is None: raise Refused('Unknown tool: ' + str(name))
            check(one, args)
            if name == 'clay_read': return {'content': [{'type': 'text', 'text': body_of(films.read(args))}]}
            return {'content': getattr(films, name[5:])(args)}
        except Refused as e: return {'isError': True, 'content': [{'type': 'text', 'text': str(e)}]}
        except Exception as e: return {'isError': True, 'content': [{'type': 'text', 'text': f'{type(e).__name__}: {e}'}]}
    try:
        for line in sys.stdin.buffer:
            try: q = json.loads(line)
            except ValueError: say(id=None, error={'code': -32700, 'message': 'Parse error'}); continue
            if not isinstance(q, dict) or q.get('id') is None: continue
            m, i, p = q.get('method'), q['id'], q.get('params') or {}
            if m == 'initialize':
                say(id=i, result={'protocolVersion': p.get('protocolVersion', '2025-06-18'), 'capabilities': {'tools': {}},
                        'serverInfo': {'name': 'godot-clay', 'version': '1.0.0'},
                'instructions': 'One film, drawn by a Godot that stays open. Every save answers with a picture of the frames you name. '
                    'Say little between calls and close with one or two short lines.'})
            elif m == 'ping': say(id=i, result={})
            elif m == 'tools/list': say(id=i, result={'tools': TOOLS})
            elif m == 'tools/call': say(id=i, result=call(p))
            else: say(id=i, error={'code': -32601, 'message': 'Method not found'})
    finally: films.godot.end()
if __name__ == '__main__': main()
