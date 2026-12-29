"""The scene tool for agents (demo/cozy/kit/mcp.py): one film from the first call to the last, faults on the way too. License: AGPL-3.0-or-later (godot_clay).
   python tests/test_mcp.py          needs a graphics card and GODOT (.clay.env); about 20 s"""
import base64, json, shutil, subprocess, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]; NAME = 'zz_test_mcp'; HERE = ROOT / 'demo/cozy' / NAME
sys.path.insert(0, str(ROOT / 'demo/cozy/kit'))
import mcp
SCENE = '''length(48)
light("indoor",{"level":.5,"back":"#807860"})
for x in [-1,1]:
  if x<0:
    box("",[.1,2.6,6],mat("#8d9670",{"mottle":"#4f5737","grain":.3}),x,0,3)
  else: box("",[.1,2.6,6],"#8d9670",x,0,3)
box("",[2,.1,6],mat("#8a6a4a",{"material":"wood"}),0,0,3)
var d=group("Door","",-.45,.1,0)
box(d,[.9,2.05,.05],mat("#c01010",{"finish":"satin"}),.45)
cyl(d,[.02,.04,.1],"#c0a050",.8,1,.05)
move(d,func(f):return [0,0,0,0,-f,0])
lamp("",0,2.3,3)
var b=ball("",.06,mat("#ffd9a0",{"glow":2}),0,2.4,3)
level(b,func(f):return .2 if f>24 else 1.)
shot(0,func(f,u):return [0,1.4,mix(6,3,u),0,1.2,0,24,0])
shot(30,{"mm":35,"pos":[0,1.4,4],"aim":"Door"})
'''
fails = 0
def ok(good, what):
    global fails
    if not good: fails += 1; print('FAIL', what)
def main():
    if HERE.exists(): sys.exit(f'{HERE} is there already: take it away first')
    ok(mcp.body_of(mcp.whole(SCENE)) == mcp.tabbed(SCENE), 'a body comes back as it was sent, spaces made tabs')
    ok('\t\tbox(' in mcp.tabbed(SCENE), 'two steps of spaces are two tabs')
    p = subprocess.Popen([sys.executable, str(ROOT / 'demo/cozy/kit/mcp.py'), '--film', NAME], stdin=subprocess.PIPE, stdout=subprocess.PIPE); n = 0
    def ask(method, **params):
        nonlocal n; n += 1; p.stdin.write(json.dumps({'jsonrpc': '2.0', 'id': n, 'method': method, 'params': params}).encode() + b'\n'); p.stdin.flush()
        return json.loads(p.stdout.readline())
    def call(tool, **args):
        r = ask('tools/call', name='clay_' + tool, arguments=args)['result']
        return r.get('isError', False), r['content'][0]['text'], base64.b64decode(r['content'][1]['data']) if len(r['content']) > 1 else b''
    try:
        ok(ask('initialize', protocolVersion='2025-06-18')['result']['serverInfo']['name'] == 'godot-clay', 'initialize')
        ok(len(ask('tools/list')['result']['tools']) == 5, 'five tools'); ok('error' in ask('nothing'), 'an unknown method is an error')
        ok(call('look', frames=[0])[0], 'no film yet'); bad, said, first = call('write', source=SCENE, frames=[0, 40])
        ok(not bad and first[:2] == b'\xff\xd8', 'write gives a picture: ' + said); ok(said == 'ok', 'nothing to say: ' + said)
        ok(call('look', frames=[0, 40])[2] == first, 'the same frames are the same picture')
        ok(call('look', frames=[0])[2] != call('look', frames=[29])[2], 'the film moves')
        bad, said, _ = call('edit', edits=[['#c01010', '#10c010'], ['nowhere', 'x']], frames=[0])
        ok(bad and 'nowhere' in said and '#c01010' in call('read')[1], 'one bad edit: nothing is changed')
        bad, said, now = call('edit', edits=[['#c01010', '#10c010']], frames=[0, 40]); ok(not bad and now != first, 'an edit is seen: ' + said)
        bad, said, _ = call('edit', edits=[['length(48)', 'length(48)\nnonsense(1)']], frames=[0])
        ok(bad and 'line 2' in said and 'nonsense' in said, 'a fault is told with its line: ' + said)
        ok(not call('edit', edits=[['nonsense(1)\n', '']], frames=[0])[0], 'and can be mended')
        ok('walkTo' in call('words', topic='skills')[1] and 's.' in call('words', topic='set')[1], 'words')
        ok(call('write', source='x', frames=[])[0], 'no frames: refused')
        ok(call('write', film='park', source=SCENE, frames=[0])[0], 'a film written by hand is left alone')
    finally:
        p.stdin.close(); p.wait(20); shutil.rmtree(HERE, ignore_errors=True)
    ok(not list((ROOT / 'out/.stay').glob(f'mcp_{p.pid}')), 'nothing is left behind'); print(f'mcp: {fails} fails'); sys.exit(1 if fails else 0)
main()
