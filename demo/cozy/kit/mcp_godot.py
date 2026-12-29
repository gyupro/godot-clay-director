"""The Godot of mcp.py: one that stays open and takes jobs through files (addons/godot_clay/cli/stay.gd), and the line for the graphics card
(tools/gpu_queue.sh).
License: AGPL-3.0-or-later (godot_clay). It is nobody else's: bin/stay.sh never hands it a job, so no lock is needed for it."""
import os, re, shutil, subprocess, threading, time
from pathlib import Path
ROOT = Path(__file__).resolve().parents[3]; HOME = ROOT / 'demo/cozy'; JOB = 'res://demo/cozy/kit/film.gd'
LIMIT = 120          # seconds a job may take

def settings():
    """What .clay.env says, and the environment over it."""
    out = {}; f = ROOT / '.clay.env'
    for r in f.read_text(encoding='utf-8').splitlines() if f.is_file() else []:
        m = re.match(r'\s*:\s*"\$\{(\w+):=(.*)\}"\s*$', r) or re.match(r'\s*(?:export\s+)?(\w+)=["\']?(.*?)["\']?\s*$', r)
        if m: out[m[1]] = m[2]
    return {**out, **{k: v for k, v in os.environ.items() if k in ('GODOT', 'COZYCLAY') or k.startswith(('CLAY_', 'GPU_'))}}

class Line:
    """One program at a time on the graphics card. Same files as gpu_queue.sh: a folder that is the lock, a beat in it, tickets of those who wait."""
    def __init__(self, env):
        wrap = env.get('CLAY_WRAP', ''); m = re.search(r'GPU_LOCK=(\S+)', wrap)
        self.lock = Path(env.get('GPU_LOCK') or (m[1] if m else ROOT / 'out/.gpu.lock')) if 'gpu_queue' in wrap else None
        m = re.search(r'GPU_CORNER=(\S+)', wrap); self.corner = env.get('GPU_CORNER') or (m[1] if m else '-32000,-32000'); self.mine = False
    def wait(self, came):
        """True when it is our turn. Who came before us and still waits (his ticket is written every second) goes first."""
        if self.lock is None: return True
        for t in Path(str(self.lock) + '.line').glob('*-*'):
            try:
                if int(t.name.split('-')[0]) < came * 1e9 and time.time() - t.stat().st_mtime < 5: return False
            except (ValueError, OSError): pass
        try: self.lock.mkdir(parents=True)
        except FileExistsError:
            try: old = time.time() - (self.lock / 'beat').stat().st_mtime
            except OSError: old = 0
            if old > 90: shutil.rmtree(self.lock, ignore_errors=True)          # left behind by a program that was killed
            return False
        except OSError: return False
        self.mine = True; (self.lock / 'owner').write_text(f'{os.getpid()} {time.strftime("%H:%M:%S")} mcp.py'); self.beat(); return True
    def beat(self):
        if self.mine: (self.lock / 'beat').write_text(str(time.monotonic_ns()))
    def leave(self):
        if self.mine: self.mine = False; shutil.rmtree(self.lock, ignore_errors=True)

class Godot:
    def __init__(self, warm):
        self.env = settings(); self.line = Line(self.env); self.room = ROOT / f'out/.stay/mcp_{os.getpid()}'; self.room.mkdir(parents=True, exist_ok=True)
        (ROOT / 'out/.stay/.gitignore').write_text('*\n')
        self.program = None; self.n = 0; self.busy = threading.Lock()
        if warm: threading.Thread(target=self._warm, daemon=True).start()
    def _warm(self):
        try: self.job(['mode=words', 'topic=skills'])          # it then has read the scripts of a drawing as well
        except Exception: pass                                 # said when the first picture is asked for
    def _start(self):
        if self.program and self.program.poll() is None and (self.room / 'ready').exists(): return
        self._stop()
        for n in ('ready', 'pid', 'beat', 'job', 'taken', 'done', 'stop', 'said', 'log'): (self.room / n).unlink(missing_ok=True)
        driver = self.env.get('CLAY_DRIVER')
        cmd = [self.env.get('GODOT', 'godot'), *(['--rendering-driver', driver] if driver else []), '--position', '-32000,-32000', '--resolution', '64x64',
                '--path', str(ROOT),
            '-s', 'res://addons/godot_clay/cli/stay.gd', '--', 'stay=' + self.room.as_posix(), 'idle=3600']
        with open(self.room / 'log', 'wb') as log:
            self.program = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, creationflags=getattr(subprocess,
                    'CREATE_NO_WINDOW', 0))
        end = time.time() + 60
        while not (self.room / 'ready').exists():
            if self.program.poll() is not None or time.time() > end: raise RuntimeError('Godot does not start: ' + self._log()[-1500:])
            time.sleep(0.02)
    def _log(self): return (self.room / 'log').read_text(encoding='utf-8', errors='replace')
    def _said(self, name, job):
        """The rest of a line that begins with the job's name, None while it is not there."""
        try: t = (self.room / name).read_text(encoding='utf-8').split()
        except OSError: return None
        return (t[1] if len(t) > 1 else '') if t and t[0] == job else None
    def job(self, given):
        """(exit code, what it said)"""
        with self.busy:
            for again in range(3):
                self._start(); r = self._once(given)
                if r[0] != 'again': return r
            raise RuntimeError('Godot ends in the middle of the work: ' + self._log()[-1500:])
    def _once(self, given):
        self.n += 1; job = f'{time.time_ns() // 1000}_{os.getpid()}'; came = time.time(); turn = self.room / f'turn_{self.n}'
        draws = 'mode=draw' in given; room = self.room
        env = [f'{k}={v}' for k, v in self.env.items() if k == 'COZYCLAY' or k.startswith('CLAY_')]
        rows = [job, self.line.corner if draws else '-32000,-32000', *env, '', JOB, *given, *([f'turn={turn.as_posix()}'] if draws else []), 'end']
        (room / 'here').write_text(job + ' 0'); (room / 'job.new').write_text('\n'.join(rows) + '\n', encoding='utf-8', newline='\n')
        os.replace(room / 'job.new', room / 'job'); second = 0
        try:
            while True:
                r = self._said('done', job)
                if r is not None:
                    if r == 'again': self._stop(); return 'again', ''
                    return int(r) if r.lstrip('-').isdigit() else 1, (room / 'said').read_text(encoding='utf-8', errors='replace')
                if self.program.poll() is not None: return 'again', ''
                if draws and not self.line.mine and Path(f'{turn}.0.ask').exists() and not Path(f'{turn}.0.go').exists() and self.line.wait(came):
                    Path(f'{turn}.0.go').touch()
                if self.line.mine and Path(f'{turn}.0.over').exists(): self.line.leave()
                if int(time.time() - came) != second:
                    second = int(time.time() - came); self.line.beat(); (room / 'here').write_text(f'{job} {second}')
                    waiting = draws and Path(f'{turn}.0.ask').exists() and not Path(f'{turn}.0.go').exists()
                    if second > (600 if waiting else LIMIT):
                        self._stop()
                        raise RuntimeError('Another program holds the graphics card' if waiting else f'Ended after {second} s: ' + self._log()[-1500:])
                time.sleep(0.01)
        finally:
            self.line.leave()
            for w in ('ask', 'go', 'over'): Path(f'{turn}.0.{w}').unlink(missing_ok=True)
    def _stop(self):
        if self.program and self.program.poll() is None:
            (self.room / 'stop').write_text('all')
            try: self.program.wait(3)
            except subprocess.TimeoutExpired: self.program.kill(); self.program.wait(5)
        self.program = None
    def end(self): self._stop(); self.line.leave(); shutil.rmtree(self.room, ignore_errors=True)
