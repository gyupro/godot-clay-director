extends RefCounted
## Names of exported files: a title as a slug, what a file system refuses taken out, and a free name beside the files that are there already.
## Ported from CozyClay 3.3.10: src/export-workspace.js (sanitizeExportName, collisionName), src/keyframe-pack.js (slugifyTitle).
## The table of letters is taken from the Unicode Character Database 15.1.0 (Copyright 1991-present Unicode, Inc., Unicode License v3): "at.long.text", at in base 36.
## License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const NONE := "cozyclay-export"
const LONGEST := 180
const TRIES := 10000
const _PLAIN := "4q.1.a 4y.1.23 55.1.1o 58.3.1-41-23-4 5c.2.a-a-a-a-a-a- 5j.2.c-e-e-e-e-i-i-i-i- 5t.2.n-o-o-o-o-o- 61.2.u-u-u-u-y- 68.2.a-a-a-a-a-a- 6f.2.c-e-e-e-e-i-i-i-i- 6p.2.n-o-o-o-o-o- 6x.2.u-u-u-u-y- 73.2.y-a-a-a-a-a-a-c-c-c-c-c-c-c-c-d-d- 7m.2.e-e-e-e-e-e-e-e-e-e-g-g-g-g-g-g-g-g-h-h- 88.2.i-i-i-i-i-i-i-i-i- 8i.2.ijijj-j-k-k- 8p.2.l-l-l-l-l-l-l-l- 8z.2.n-n-n-n-n-n--n 98.2.o-o-o-o-o-o- 9g.2.r-r-r-r-r-r-s-s-s-s-s-s-s-s-t-t-t-t- a0.2.u-u-u-u-u-u-u-u-u-u-u-u-w-w-y-y-y-z-z-z-z-z-z- an.1.s bk.2.o-o- bz.2.u-u- ck.3.dz-dz-dz- cn.2.ljljljnjnjnja-a-i-i-o-o-u-u-u-u-u-u-u-u-u-u- da.2.a-a-a-a- di.2.g-g-k-k-o-o-o-o- ds.2.j-dzdzdzg-g- e0.2.n-n-a-a- e8.2.a-a-a-a-e-e-e-e-i-i-i-i-o-o-o-o-r-r-r-r-u-u-u-u-s-s-t-t- f2.2.h-h- fa.2.a-a-e-e-o-o-o-o-o-o-o-o-y-y- j4.1.h j6.1.jr jb.1.wy kh.1.lsx 5s3.1.a 5s7.1.bde 5sd.1.g 5sf.1.km 5si.1.o 5sm.1.ptu 5sr.1.v 5sy.1.iruv 5uk.1.c 5uo.1.f 5vf.1.z 5xc.2.a-a-b-b-b-b-b-b-c-c-d-d-d-d-d-d-d-d-d-d-e-e-e-e-e-e-e-e-e-e-f-f-g-g-h-h-h-h-h-h-h-h-h-h-i-i-i-i-k-k-k-k-k-k-l-l-l-l-l-l-l-l-m-m-m-m-m-m-n-n-n-n-n-n-n-n-o-o-o-o-o-o-o-o-p-p-p-p-r-r-r-r-r-r-r-r-s-s-s-s-s-s-s-s-s-s-t-t-t-t-t-t-t-t-u-u-u-u-u-u-u-u-u-u-v-v-v-v-w-w-w-w-w-w-w-w-w-w-x-x-x-x-y-y-z-z-z-z-z-z-h-t-w-y-a-s- 61s.2.a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-a-e-e-e-e-e-e-e-e-e-e-e-e-e-e-e-e-i-i-i-i-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-o-u-u-u-u-u-u-u-u-u-u-u-u-u-u-y-y-y-y-y-y-y-y- 6eo.1.0i 6es.1.456789 6f3.1.n0123456789 6fk.1.aeox 6fp.1.hklmnpst 6g8.2.-s 6io.3.a-ca-s 6it.3.c-oc-u 6iy.1.g 6j2.1.h 6j7.1.l 6ja.2.-o 6ju.1.k 6jv.2.a- 6jz.1.e 6k4.1.o 6k9.1.i 6km.1.deij 6kw.3.1-71-9 6ky.4.1-10 6kz.3.1-32-31-52-53-54-51-65-61-83-85-87-8 6lb.2.1- 6lc.1.i 6ld.2.ii 6le.3.iii 6lf.2.iv 6lg.1.v 6lh.2.vi 6li.3.vii 6lj.4.viii 6lk.2.ix 6ll.1.x 6lm.2.xi 6ln.3.xii 6lo.1.lcdmi 6lt.2.ii 6lu.3.iii 6lv.2.iv 6lw.1.v 6lx.2.vi 6ly.3.vii 6lz.4.viii 6m0.2.ix 6m1.1.x 6m2.2.xi 6m3.3.xii 6m4.1.lcdm 6mh.3.0-3 76o.1.123456789 76x.2.1011121314151617181920 778.3.-1--2--3--4--5--6--7--8--9- 77h.4.-10--11--12--13--14--15--16--17--18--19--20- 77s.2.1-2-3-4-5-6-7-8-9- 781.3.10-11-12-13-14-15-16-17-18-19-20--a--b--c--d--e--f--g--h--i--j--k--l--m--n--o--p--q--r--s--t--u--v--w--x--y--z- 792.1.abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz0 8sc.1.j 9xt.2.212223242526272829303132333435 a0h.2.3637383940414243444546474849501-2-3-4-5-6-7-8-9- a15.3.10-11-12- a18.2.-g a19.3.erg a1a.2.e- a54.2.0-1-2-3-4-5-6-7-8-9- a5e.3.10-11-12-13-14-15-16-17-18-19-20-21-22-23-24-h-a a5u.2.da a5w.3.bar a5x.2.o-pcdm a60.3.dm2dm3 a68.2.p-n- a6b.2.m-k- a6g.3.cal a6h.4.kcal a6i.2.p-n- a6l.2.-gmgkg-z a6p.3.k-z a6q.2.-z-z-z-lmldlklfmnm-mmmcmkm a73.3.mm2cm2 a75.2.m2 a76.3.km2mm3cm3 a79.2.m3 a7a.3.km3m-s a7c.4.m-s2 a7d.2.-a a7e.3.k-a a7f.2.-a-a a7h.3.rad a7i.5.rad-s a7j.6.rad-s2 a7k.2.psns-smsp-n- a7r.2.m-k- a7u.2.p-n- a7x.2.m-k- a80.2.k- a82.4.a-m- a83.2.-qcccd a86.3.-kg-o- a88.2.d--yha a8c.2.in a8f.2.ktlmln a8i.3.log a8j.2.lxmb a8l.3.milmol a8o.4.p-m- a8r.2.sr-v-b-m-m1-2-3-4-5-6-7-8-9- a95.3.10-11-12-13-14-15-16-17-18-19-20-21-22-23-24-25-26-27-28-29-30-31-gal 1dkw.2.fffifl 1dkz.3.ffiffl 1dl1.2.stst 1eds.1.0123456789 1ee9.1.abcdefghijklmnopqrstuvwxyz 1ef5.1.abcdefghijklmnopqrstuvwxyz 1g2t.1.q 2j1s.1.0123456789 2kgq.1.abcdefghijklmnopqrstuvwxyz 2ki6.1.abcdefg 2kie.1.ijklmnopqrstuvwxyz 2kjm.1.abcdefghijklmnopqrstuvwxyz 2kl2.1.abcd 2kl7.1.f 2kl9.1.hijklmn 2klh.1.pqrstuvwxyz 2kmi.1.abcdefghijklmnopqrstuvwxyz 2kny.1.abcdefghijklmnopqrstuvwxyz 2kpe.1.abcdefghijklmnopqrstuvwxyz 2kqu.1.abcdefghijklmnopqrstuvwxyz 2ksa.1.abcdefghijklmnopqrstuvwxyz 2ktq.1.abcdefghijklmnopqrstuvwxyz 2kv6.1.abcdefghijklmnopqrstuvwxyz 2kwm.1.abcdefghijklmnopqrstuvwxyz 2ky2.1.abcdefghijklmnopqrstuvwxyz 2l72.1.01234567890123456789012345678901234567890123456789 2q68.2.0-0-1-2-3-4-5-6-7-8-9- 2sc0.1.0123456789"
static var _plain := {}

static func _load() -> void:
	for row in _PLAIN.split(" "):
		var r := row.split("."); var at := 0; var long := r[1].to_int()
		for i in r[0].length(): var c := r[0].unicode_at(i); at = at * 36 + (c - 48 if c < 58 else c - 87)
		for i in r[2].length() / long: _plain[at + i] = r[2].substr(i * long, long)
## A title as small letters, digits and single hyphens. With plain an accented or a full-width letter is its plain one, else it is a gap.
static func slug(title: Variant, other: String, plain := true) -> String:
	var s: String = "" if title == null else JS.text(title); var out := ""
	if plain and _plain.is_empty(): _load()
	for i in s.length():
		var c := s.unicode_at(i); var t := "-"
		if c < 128: t = String.chr(c).to_lower()
		elif plain: t = _plain.get(c, "-")
		elif c == 0x212A: t = "k"          # the kelvin sign has a small letter of its own
		elif c == 0x130: t = "i-"          # so has a capital i with a dot
		for j in t.length():
			var k := t.unicode_at(j)
			if k >= 97 and k <= 122 or k >= 48 and k <= 57: out += t[j]
			elif not out.ends_with("-"): out += "-"
	out = out.lstrip("-").rstrip("-"); return other if out == "" else out
static func _parts(name: String) -> Array: var dot := name.rfind("."); return [name, ""] if dot <= 0 else [name.left(dot), name.substr(dot)]
## A name every file system takes; what stands before the last slash is left out.
static func clean(name: Variant) -> String:
	var s: String = "" if name == null else JS.text(name); s = s.substr(maxi(s.rfind("/"), s.rfind("\\")) + 1); var out := ""
	for i in s.length(): var c := s.unicode_at(i); out += "-" if c < 32 or c == 127 or s[i] in "<>:\"/\\|?*" else s[i]
	out = out.lstrip(Rec.BLANK + ".").rstrip(Rec.BLANK + ".")
	if out == "": return NONE
	if Rec.units(out) <= LONGEST: return out
	var p := _parts(out); return Rec.cut(p[0], maxi(1, LONGEST - Rec.units(p[1]))) + p[1]
static func numbered(name: String, i: int) -> String: var p := _parts(name); return "%s (%d)%s" % [p[0], i, p[1]]
## The first name that is not taken: itself, then "name (1).mp4" and so on; "" when none is.   taken: func(name) -> bool
static func free_name(name: Variant, taken: Callable) -> String:
	var first := clean(name)
	for i in TRIES:
		var n := first if i == 0 else numbered(first, i)
		if not taken.call(n): return n
	return ""
