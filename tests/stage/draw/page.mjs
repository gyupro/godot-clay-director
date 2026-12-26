// The page draw.mjs opens: a scene's things, lamps and stage put up as the components of CozyClay 3.3.10 do it (props.jsx, room.jsx, stage-sky.jsx, stage-capture.jsx),
// with its own modules, and each frame read back as an export reads it.      License: AGPL-3.0-or-later (godot_clay).
import { flatTexture } from "/made/words.mjs"; import { textIsSolid, textLayout } from "/src/text/text-record.js"; import { Font } from "three/examples/jsm/loaders/FontLoader.js"; import { TextGeometry } from "three/examples/jsm/geometries/TextGeometry.js";
import * as THREE from "three"; import "/src/soft-shadows.js";
import { stageLook } from "/src/stage-lighting.js"; import { followSet } from "/src/stage-shadow-fit.js"; import { lookMaterial } from "/src/material-look.js"; import { autoFlat } from "/src/auto-flat.js"; import { applyPoseFade } from "/src/pose-fade.js"; import { sculptInstance, tintSculpt } from "/src/shared-sculpt.js";
import { normalizeSceneObject, isEffectivelyHidden } from "/src/scene-objects.js"; import { sceneObjectTravelMatrixAt, trackShown } from "/src/object-travel.js"; import { capPracticalLights } from "/src/object-look.js"; import { placeObjectLook } from "/src/scene-light-place.js"; import { createFinish, FINISH_LOOKS } from "/src/stage-finish.js"; import { installOcclusion } from "/src/stage-occlusion.js"; import { coplanarDepthRanks } from "/src/coplanar-depth.js";
import { analyzedMap, decodeEnvironment, halfMapFromFloats } from "/src/stage-hdr-image.js"; import { BUILTIN_HEIGHT, BUILTIN_WIDTH, builtinEnvironmentPixels } from "/src/stage-hdr-builtins.js";
import { makeDeckMaterial, keyLightColor, STAGE_SIZE } from "/made/room.mjs"; import { gradientSky, environmentMap, prefiltered } from "/made/sky.mjs"; import { makeLight } from "/made/lamp.mjs"; import { instantiateMesh } from "/made/model.mjs"; import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
const post = (to, body) => fetch(to, { method: "POST", body }), rad = Math.PI / 180, gl = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); gl.shadowMap.enabled = true; gl.shadowMap.type = THREE.PCFShadowMap; gl.toneMapping = THREE.ACESFilmicToneMapping; const finish = createFinish();
const SHAPES = { sphere: () => [new THREE.SphereGeometry(0.5, 28, 18), 0.5], capsule: () => [new THREE.CapsuleGeometry(0.35, 0.7, 6, 18), 0.7], cylinder: () => [new THREE.CylinderGeometry(0.5, 0.5, 1, 26), 0.5], cone: () => [new THREE.ConeGeometry(0.5, 1, 26), 0.5], cube: () => [new THREE.BoxGeometry(1, 1, 1), 0.5], plane: () => [new THREE.PlaneGeometry(2, 2), 0.004] }, SIZE = { capsule: [0.7, 1.4, 0.7], plane: [2, 2, 0.01] };
async function picture(url) { const t = await new THREE.TextureLoader().loadAsync(url); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t; }

/** stage-hdr-map.js store and textureOf, without the browser's asset library. */
async function hdrMap(id, url) {
	const map = analyzedMap(url ? await decodeEnvironment({ bytes: new Uint8Array(await (await fetch(url)).arrayBuffer()), type: url.endsWith(".exr") ? "image/x-exr" : url.endsWith(".hdr") ? "image/vnd.radiance" : "image/png" }) : halfMapFromFloats(BUILTIN_WIDTH, BUILTIN_HEIGHT, builtinEnvironmentPixels(id))), t = new THREE.DataTexture(map.data, map.width, map.height, THREE.RGBAFormat, THREE.HalfFloatType);
	t.mapping = THREE.EquirectangularReflectionMapping; t.colorSpace = THREE.LinearSRGBColorSpace; t.magFilter = t.minFilter = THREE.LinearFilter; t.needsUpdate = true; return { ...map, texture: t };
}

/** What props.jsx hangs in a record's group. */
async function content(o, files, rank) {
	const offset = rank > 0 ? { polygonOffset: true, polygonOffsetFactor: -rank, polygonOffsetUnits: -rank } : null, mesh = (g, m, y, cast = true) => { const n = new THREE.Mesh(g, m); n.position.y = y; n.castShadow = cast; n.receiveShadow = true; return n; };
	if (SHAPES[o.renderer]) {
		const [g, y] = SHAPES[o.renderer](), side = o.renderer === "plane" ? THREE.DoubleSide : THREE.FrontSide, look = o.material || o.finish ? lookMaterial({ material: o.material, finish: o.finish, color: o.color, side, size: SIZE[o.renderer] }, offset) : new THREE.MeshStandardMaterial({ color: o.color, roughness: 0.82, side, ...offset });
		const n = mesh(g, look, y, o.renderer !== "plane" && !(look.transmission > 0)); if (o.renderer === "plane") n.rotation.x = -Math.PI / 2; return n;
	}
	if (o.renderer === "cutout") { const map = files[o.assetId] ? await picture(files[o.assetId]) : null, n = mesh(new THREE.PlaneGeometry(o.footprint.width, o.height), new THREE.MeshStandardMaterial({ map, color: map ? o.color : "#c2c6c8", side: THREE.DoubleSide, alphaTest: map ? 0.15 : 0, alphaToCoverage: Boolean(map), roughness: 0.92, metalness: 0 }), o.height / 2); n.userData.cutoutTexture = map; return n; }
	if (o.renderer === "sculpt") { const i = sculptInstance(o.recipe); tintSculpt(i, o.color, rank); return i.group; }
	if (o.renderer === "mesh") return files[o.assetId] ? instantiateMesh((await new GLTFLoader().loadAsync(files[o.assetId])).scene, { height: o.height, color: o.color, clay: o.clay }) : mesh(new THREE.BoxGeometry(o.footprint.width, o.height, o.footprint.depth), new THREE.MeshStandardMaterial({ color: "#c2c6c8", roughness: 0.92 }), o.height / 2);
	if (o.renderer === "text") {
		const layout = textLayout(o.text), { depth, size } = o.text, g = new THREE.Group(), m = more => new THREE.MeshStandardMaterial({ color: o.color, roughness: 0.82, metalness: 0, ...more });
		if (textIsSolid(o.text)) for (const row of layout.rows.filter(r => r.text.trim())) g.add(mesh(new TextGeometry(row.text, { font: new Font(await (await fetch("/src/text/fonts/helvetiker-bold.typeface.json")).json()), size, depth, curveSegments: 6, bevelEnabled: false }).translate(row.x, row.baseline, -depth / 2), m(), 0));
		else g.add(mesh(new THREE.PlaneGeometry(layout.width, layout.height), m({ map: flatTexture(o.text, layout), side: THREE.DoubleSide, alphaTest: 0.15, alphaToCoverage: true }), layout.height / 2)); return g;
	}
	if (o.renderer === "light" && !o.lightCapped) return makeLight(o.light.type, o.light.shadow);
	return null;
}

// the depth the soft dark is worked out from, as numbers: the last target with a depth picture that was drawn into
let small = null; const turn = gl.setRenderTarget.bind(gl); gl.setRenderTarget = (t, ...more) => { if (t?.depthTexture) small = t; return turn(t, ...more); };
function depthOf(t) {
	const to = new THREE.WebGLRenderTarget(t.width, t.height, { type: THREE.FloatType, format: THREE.RGBAFormat, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter }), out = new Float32Array(t.width * t.height * 4), scene = new THREE.Scene();
	scene.add(new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: { d: { value: t.depthTexture } }, vertexShader: "void main() { gl_Position = vec4(position.xy, 0.0, 1.0); }", fragmentShader: "uniform highp sampler2D d; void main() { gl_FragColor = vec4(texelFetch(d, ivec2(gl_FragCoord.xy), 0).r); }", depthTest: false, toneMapped: false }))); scene.children[0].frustumCulled = false;
	turn(to); gl.render(scene, new THREE.Camera()); gl.readRenderTargetPixels(to, 0, 0, t.width, t.height, out); turn(null); to.dispose(); return Float32Array.from({ length: t.width * t.height }, (_, i) => out[i * 4]);
}

for (const s of await (await fetch("/scenes")).json()) {
	const [w, h] = s.size ?? [640, 360], scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(s.camera.fov, w / h, s.camera.near ?? 0.1, s.camera.far ?? 100), light = s.theme === "light", look = stageLook({ lighting: s.lighting ?? null, keyLight: s.keyLight, theme: s.theme ?? "dark" }), key = s.keyLight ?? { x: 6, y: 9, z: 4, intensity: 0.9, warmth: 0 };
	cam.position.set(...s.camera.pos); cam.lookAt(...s.camera.look_at); cam.updateMatrixWorld(true); gl.setPixelRatio(1); gl.setSize(w, h);
	// room.jsx StageLights and Room
	scene.add(new THREE.HemisphereLight(look.hemi.sky, look.hemi.ground, look.hemi.intensity), new THREE.AmbientLight(0xffffff, look.ambient)); const sun = new THREE.DirectionalLight(key.color ?? keyLightColor(key.warmth), key.intensity); sun.position.set(key.x, key.y, key.z); sun.castShadow = true; Object.assign(sun.userData, { shadowRadius: look.shadowRadius, shadowNormalBias: look.shadowNormalBias }); followSet(sun); scene.add(sun, sun.target);
	for (const [c, p, i] of [["#eef2f4", [-6, 4, -4], look.fill], ["#ffffff", [2, 3, 9], look.rim]]) { const l = new THREE.DirectionalLight(c, i); l.position.set(...p); l.userData.fillLight = true; scene.add(l, l.target); }
	if (s.deck !== false) { const deck = new THREE.Mesh(new THREE.PlaneGeometry(STAGE_SIZE, STAGE_SIZE), makeDeckMaterial(light && look.lightDeck)); deck.rotation.x = -Math.PI / 2; deck.receiveShadow = true; deck.userData.noInk = true; scene.add(deck); }
	// stage-sky.jsx StageAtmosphere, with the fog an export takes
	const map = look.hdr ? await hdrMap(look.hdr.id, (s.files ?? {})[look.hdr.id]) : null, behind = map && look.hdr.background, flat = behind ? new THREE.Color().setRGB(...map.horizon.map(v => v * look.hdr.intensity), THREE.LinearSRGBColorSpace) : new THREE.Color(look.sky), fog = look.captureFog ?? { near: 55, far: 95 };
	scene.background = behind ? map.texture : look.skyTop ? gradientSky(look.sky, look.skyTop) : flat; scene.backgroundIntensity = behind ? look.hdr.intensity : 1; scene.fog = new THREE.Fog(flat, fog.near, fog.far); gl.toneMappingExposure = look.exposure;
	if (map) { scene.environment = prefiltered(gl, map.texture).texture; scene.environmentIntensity = look.hdr.envIntensity; scene.environmentRotation.set(0, look.hdr.rotation * rad, 0); scene.backgroundRotation.set(0, look.hdr.rotation * rad, 0); } else if (look.env) { scene.environment = environmentMap(gl, look.env).texture; scene.environmentIntensity = look.envIntensity; } if (look.ao > 0) installOcclusion(scene, { strength: look.ao });
	// props.jsx Props
	const objects = (s.objects ?? []).map(o => normalizeSceneObject(o)), take = s.take ?? {}, frame = s.frame ?? 0, groups = new Map(), ranks = coplanarDepthRanks?.(objects) ?? new Map(), files = s.files ?? {};
	for (const o of capPracticalLights(objects)) {
		if (isEffectivelyHidden(o, objects, [])) continue; const g = new THREE.Group(), m = sceneObjectTravelMatrixAt(objects, o.id, frame, take), inner = await content(o, files, ranks.get?.(o.id) ?? 0); if (inner) g.add(inner);
		if (m) m.decompose(g.position, g.quaternion, g.scale); else { g.position.set(o.x, o.y ?? 0, o.z); g.rotation.set((o.rotX ?? 0) * rad, o.rot * rad, (o.rotZ ?? 0) * rad); g.scale.set(o.scaleX ?? 1, o.scaleY ?? 1, o.scaleZ ?? 1); }
		g.visible = trackShown(o.id, frame, take, objects); groups.set(o.id, [g, o]); scene.add(g); applyPoseFade(g, null, o.opacity ?? 1);
	}
	scene.updateMatrixWorld(true); for (const [g, o] of groups.values()) placeObjectLook(g, o, frame, take, (id, v) => { const at = groups.get(id); return at ? v.set(0, (at[1].height ?? 0) / 2, 0).applyMatrix4(at[0].matrixWorld) : null; });
	scene.updateMatrixWorld(true);
	// stage-capture.jsx: drawn as the canvas draws it, or through the finish
	const target = s.finish ? new THREE.WebGLRenderTarget(w, h, { colorSpace: THREE.SRGBColorSpace, samples: 4 }) : Object.assign(new THREE.WebGLRenderTarget(w, h, { colorSpace: THREE.SRGBColorSpace, samples: 4, internalFormat: "RGBA8" }), { isXRRenderTarget: true }), px = new Uint8Array(w * h * 4);
	if (s.finish) finish.render(gl, scene, cam, target, FINISH_LOOKS[s.finish]); else { gl.setRenderTarget(target); gl.render(scene, cam); } gl.readRenderTargetPixels(target, 0, 0, w, h, px); gl.setRenderTarget(null); target.dispose();
	if (s.raw && small) await post(`/raw/${s.name}`, depthOf(small));
	const c = new OffscreenCanvas(w, h), x = c.getContext("2d"), img = x.createImageData(w, h); for (let y = 0; y < h; y += 1) img.data.set(px.subarray((h - 1 - y) * w * 4, (h - y) * w * 4), y * w * 4); for (let i = 3; i < img.data.length; i += 4) img.data[i] = 255; x.putImageData(img, 0, 0); await post("/shot/" + s.name, await c.convertToBlob({ type: "image/png" }));
	for (const [g] of groups.values()) scene.remove(g);
}
await post("/done", "");
