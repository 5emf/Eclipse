// Eclipse control: draws the aura previews (auraview_core.ts) with three.js (npm "three", 0.160 or newer).
//   const v = createAuraViewer(div, { assetBase, textureUrl });  v.show(entry);  v.dispose();
// One WebGL canvas; drag to turn round the rig, wheel to zoom. Particle pictures: Roblox's own (rbxasset://)
// ones are drawn here as soft shapes; uploaded ones (rbxassetid://N) come from textureUrl(N) (the edge function's
// "assetImages" action) and fall back to a soft glow while loading or when Roblox does not give the picture.
// What is approximate: no bloom (neon is drawn flat-bright), beams always face the camera, trails need movement
// (the "walk" switch), meshes (SpecialMesh / MeshPart) are drawn as their part's box, Highlight as a tinted body.
import { RoundedBoxGeometry } from "three/examples/jsm/geometries/RoundedBoxGeometry.js";
import * as THREE from "three";
import * as C from "./auraview_core";

export interface ViewerOptions {
  assetBase: string;                                       // raw GitHub base, ends with "/"
  textureUrl?: (assetId: string) => Promise<string | null>; // an uploaded picture's URL / data URL, or null
  color?: C.RGB;                                           // colour for auras that take one (built-in)
  still?: boolean;                                         // no animation loop: only snapshot() draws (gallery pictures)
}
export interface AuraViewer {
  show(e: C.CatalogEntry): Promise<void>;
  setRig(r: "Original" | "R6" | "R15"): void;
  setMotion(name:string):void;
  setColor(c: C.RGB): void;
  snapshot(e: C.CatalogEntry, w: number, h: number, seconds?: number): Promise<string>;
  dispose(): void;
  readonly info: { particles: number; prims: number; missingTextures: number };
}

// ---- soft pictures for Roblox's own particle textures (drawn, not copied)
function canvasTex(draw: (g: CanvasRenderingContext2D, s: number) => void): THREE.Texture {
  const s = 128, c = document.createElement("canvas");
  c.width = c.height = s;
  const g = c.getContext("2d")!;
  draw(g, s);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
function radial(g: CanvasRenderingContext2D, s: number, stops: [number, string][]) {
  const r = g.createRadialGradient(s / 2, s / 2, 0, s / 2, s / 2, s / 2);
  for (const [k, c] of stops) r.addColorStop(k, c);
  g.fillStyle = r; g.fillRect(0, 0, s, s);
}
const DRAWN: Record<string, () => THREE.Texture> = {
  glow: () => canvasTex((g, s) => radial(g, s, [[0, "rgba(255,255,255,1)"], [0.35, "rgba(255,255,255,0.55)"], [1, "rgba(255,255,255,0)"]])),
  spark: () => canvasTex((g, s) => {
    radial(g, s, [[0, "rgba(255,255,255,1)"], [0.15, "rgba(255,255,255,0.6)"], [0.5, "rgba(255,255,255,0)"]]);
    g.globalCompositeOperation = "lighter"; g.fillStyle = "rgba(255,255,255,0.9)";
    for (const [w, h] of [[s, 4], [4, s]]) g.fillRect((s - w) / 2, (s - h) / 2, w, h);
  }),
  smoke: () => canvasTex((g, s) => {
    for (let i = 0; i < 9; i++) {
      const x = s / 2 + Math.cos(i * 2.4) * s * 0.18, y = s / 2 + Math.sin(i * 2.4) * s * 0.18, r = s * (0.22 + (i % 3) * 0.05);
      const gr = g.createRadialGradient(x, y, 0, x, y, r);
      gr.addColorStop(0, "rgba(255,255,255,0.35)"); gr.addColorStop(1, "rgba(255,255,255,0)");
      g.fillStyle = gr; g.fillRect(0, 0, s, s);
    }
  }),
  fire: () => canvasTex((g, s) => {
    const gr = g.createRadialGradient(s / 2, s * 0.62, 0, s / 2, s * 0.55, s * 0.48);
    gr.addColorStop(0, "rgba(255,255,255,1)"); gr.addColorStop(0.4, "rgba(255,255,255,0.6)"); gr.addColorStop(1, "rgba(255,255,255,0)");
    g.fillStyle = gr; g.beginPath(); g.ellipse(s / 2, s * 0.55, s * 0.3, s * 0.45, 0, 0, Math.PI * 2); g.fill();
  }),
  // an uploaded picture that is not loaded (yet): a small faint dot, so big particles do not wash the view white
  missing: () => canvasTex((g, s) => radial(g, s, [[0, "rgba(255,255,255,0.55)"], [0.25, "rgba(255,255,255,0.18)"], [0.6, "rgba(255,255,255,0)"]])),
  ring: () => canvasTex((g, s) => radial(g, s, [[0, "rgba(255,255,255,0)"], [0.7, "rgba(255,255,255,0)"], [0.85, "rgba(255,255,255,0.9)"], [1, "rgba(255,255,255,0)"]])),
};

// ---- particles: one instanced quad per emitter, turned to the camera in the vertex shader
const VERT = `
attribute vec3 iPos; attribute vec4 iColor; attribute vec3 iMisc; attribute vec3 iAxis;
uniform float uGrid; uniform int uMode;
varying vec4 vColor; varying vec2 vUv;
void main() {
  float size = iMisc.x, rot = radians(iMisc.y), frame = iMisc.z;
  vec2 c = position.xy * size;
  float cs = cos(rot), sn = sin(rot);
  c = vec2(c.x * cs - c.y * sn, c.x * sn + c.y * cs);
  vec4 mv = modelViewMatrix * vec4(iPos, 1.0);
  vec3 right = vec3(1.0, 0.0, 0.0), up = vec3(0.0, 1.0, 0.0);
  if (uMode == 1) { vec3 wu = normalize((viewMatrix * vec4(0.0, 1.0, 0.0, 0.0)).xyz); up = wu; right = normalize(cross(up, vec3(0.0, 0.0, 1.0))); }
  if (uMode >= 2 && length(iAxis) > 1e-5) {
    vec3 ax = normalize((viewMatrix * vec4(iAxis, 0.0)).xyz);
    if (uMode == 2) { up = ax; right = normalize(cross(up, vec3(0.0, 0.0, 1.0))); }
    else { mv = modelViewMatrix * vec4(iPos, 1.0); vec3 a = normalize(cross(ax, vec3(0.0, 0.0, 1.0))); right = a; up = normalize(cross(ax, a)); }
  }
  mv.xyz += right * c.x + up * c.y;
  gl_Position = projectionMatrix * mv;
  vColor = iColor;
  float g = max(uGrid, 1.0);
  vec2 cell = vec2(mod(frame, g), floor(frame / g));
  vUv = (vec2(uv.x, 1.0 - uv.y) + cell) / g; vUv.y = 1.0 - vUv.y;
}`;
const FRAG = `
uniform sampler2D uTex; uniform float uLight;
varying vec4 vColor; varying vec2 vUv;
void main() {
  vec4 t = texture2D(uTex, vUv);
  float a = t.a * vColor.a;
  if (a < 0.003) discard;
  gl_FragColor = vec4(t.rgb * vColor.rgb * a, a * (1.0 - uLight));
}`;
class ParticleMesh {
  mesh: THREE.InstancedMesh;
  geo: THREE.InstancedBufferGeometry;
  mat: THREE.ShaderMaterial;
  pos: Float32Array; col: Float32Array; misc: Float32Array; axis: Float32Array;
  constructor(public cap: number, tex: THREE.Texture) {
    const quad = new THREE.PlaneGeometry(1, 1);
    this.geo = new THREE.InstancedBufferGeometry();
    this.geo.index = quad.index;
    this.geo.setAttribute("position", quad.getAttribute("position"));
    this.geo.setAttribute("uv", quad.getAttribute("uv"));
    this.pos = new Float32Array(cap * 3); this.col = new Float32Array(cap * 4); this.misc = new Float32Array(cap * 3); this.axis = new Float32Array(cap * 3);
    this.geo.setAttribute("iPos", new THREE.InstancedBufferAttribute(this.pos, 3));
    this.geo.setAttribute("iColor", new THREE.InstancedBufferAttribute(this.col, 4));
    this.geo.setAttribute("iMisc", new THREE.InstancedBufferAttribute(this.misc, 3));
    this.geo.setAttribute("iAxis", new THREE.InstancedBufferAttribute(this.axis, 3));
    this.mat = new THREE.ShaderMaterial({ vertexShader: VERT, fragmentShader: FRAG, transparent: true, depthWrite: false,
      uniforms: { uTex: { value: tex }, uGrid: { value: 1 }, uMode: { value: 0 }, uLight: { value: 1 } },
      blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor });
    this.mesh = new THREE.InstancedMesh(this.geo, this.mat, cap);
    this.mesh.frustumCulled = false;
  }
  dispose() { this.geo.dispose(); this.mat.dispose(); }
}

export function createAuraViewer(host: HTMLElement, opts: ViewerOptions): AuraViewer {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false, preserveDrawingBuffer: true });
  renderer.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  host.appendChild(renderer.domElement);
  renderer.domElement.style.display = "block";
  renderer.domElement.style.width = "100%"; renderer.domElement.style.height = "100%";
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0b0a0d);
  const camera = new THREE.PerspectiveCamera(50, 1, 0.1, 2000);
  scene.add(new THREE.HemisphereLight(0xbfc8ff, 0x201820, 1.1));
  const sun = new THREE.DirectionalLight(0xffffff, 1.4); sun.position.set(6, 12, 8); scene.add(sun);
  const floor = new THREE.Mesh(new THREE.CircleGeometry(14, 64), new THREE.MeshStandardMaterial({ color: 0x17151b, roughness: 1 }));
  floor.rotation.x = -Math.PI / 2; scene.add(floor);
  const grid = new THREE.PolarGridHelper(14, 16, 8, 64, 0x2a2830, 0x2a2830); scene.add(grid);
  const label = document.createElement("div");
  Object.assign(label.style, { position: "absolute", pointerEvents: "none", transform: "translate(-50%,-100%)", textAlign: "center",
    font: "900 16px Inter, system-ui, sans-serif", textShadow: "0 0 3px #000, 0 0 2px #000", whiteSpace: "nowrap" });
  if (getComputedStyle(host).position === "static") host.style.position = "relative";
  host.appendChild(label);

  // ---- textures
  const drawn: Record<string, THREE.Texture> = {};
  const loaded = new Map<string, THREE.Texture | null>();
  const loader = new THREE.TextureLoader();
  let missing = 0;
  const texFor = (raw: string): THREE.Texture => {
    const key = C.textureKey(raw);
    if (DRAWN[key]) return (drawn[key] ||= DRAWN[key]());
    if (loaded.has(key)) return loaded.get(key) || (drawn.missing ||= DRAWN.missing());
    loaded.set(key, null);
    const url = key.startsWith("rbx:") ? (opts.textureUrl ? opts.textureUrl(key.slice(4)) : Promise.resolve(null)) : Promise.resolve(key);
    url.then((u) => {
      if (!u) { missing++; return; }
      loader.load(u, (t) => { t.colorSpace = THREE.SRGBColorSpace; if(disposed)t.dispose();else loaded.set(key, t); }, undefined, () => { missing++; });
    }).catch(() => { missing++; });
    return (drawn.missing ||= DRAWN.missing());
  };

  // ---- pools
  const group = new THREE.Group(); scene.add(group);
  const geos: Record<C.Shape, THREE.BufferGeometry> = {
    block: new THREE.BoxGeometry(1, 1, 1), ball: new THREE.SphereGeometry(0.5, 24, 16),
    cylinder: new THREE.CylinderGeometry(0.5, 0.5, 1, 32).rotateZ(Math.PI / 2), // Roblox cylinders run along X
    wedge: (() => { // Roblox WedgePart: full at the back and the bottom, slope down to the front
      const g = new THREE.BufferGeometry();
      const v = [-0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, -0.5, 0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, 0.5];
      const idx = [0, 2, 1, 0, 3, 2, 3, 4, 5, 3, 5, 2, 0, 1, 5, 0, 5, 4, 0, 4, 3, 1, 2, 5];
      g.setAttribute("position", new THREE.Float32BufferAttribute(v, 3)); g.setIndex(idx); g.computeVertexNormals();
      return g.toNonIndexed();
    })(),
  };
  const primPool: THREE.Mesh[] = [];
  const rounded = new RoundedBoxGeometry(1,1,1,3,.12);
  const head = new RoundedBoxGeometry(1,1,1,5,.34);
  let generation=0,disposed=false;
  const rigPool: THREE.Mesh[] = [];
  const pmeshes = new Map<C.EmitterSim, ParticleMesh>();
  const beamPool: THREE.Mesh[] = [];
  const trailHist = new Map<string, { a: C.V3; b: C.V3; t: number }[]>();
  const trailPool: THREE.Mesh[] = [];
  const glowPool: THREE.Sprite[] = [];
  const m4 = new THREE.Matrix4();
  const setCF = (o: THREE.Object3D, c: C.CF, s: C.V3) => {
    m4.set(c[3], c[4], c[5], c[0], c[6], c[7], c[8], c[1], c[9], c[10], c[11], c[2], 0, 0, 0, 1);
    o.matrixAutoUpdate = false; o.matrixWorldNeedsUpdate=true;
    o.matrix.copy(m4).multiply(new THREE.Matrix4().makeScale(s[0] || 0.001, s[1] || 0.001, s[2] || 0.001));
  };
  const color = (c: C.RGB) => new THREE.Color(c[0] / 255, c[1] / 255, c[2] / 255);

  // ---- state
  let current: C.Aura | null = null, entry: C.CatalogEntry | null = null;
  let rigChoice: "Original" | "R6" | "R15" = "Original", motion = "idle", tint: C.RGB = opts.color || [255, 122, 47];
  let t = 0, last = performance.now(), raf = 0, info = { particles: 0, prims: 0, missingTextures: 0 };
  let yaw = 2.73, pitch = 0.18, dist = 16, target = new THREE.Vector3(0, 3, 0);

  const placeCamera = () => {
    const distance=dist/Math.min(1, camera.aspect);
    camera.position.set(target.x + Math.sin(yaw) * Math.cos(pitch) * distance, target.y + Math.sin(pitch) * distance, target.z + Math.cos(yaw) * Math.cos(pitch) * distance);
    camera.lookAt(target);
  };
  const el = renderer.domElement;
  let drag: { x: number; y: number } | null = null;
  el.addEventListener("pointerdown", (ev) => { drag = { x: ev.clientX, y: ev.clientY }; el.setPointerCapture(ev.pointerId); });
  el.addEventListener("pointermove", (ev) => { if (!drag) return; yaw -= (ev.clientX - drag.x) * 0.008; pitch = Math.max(-0.2, Math.min(1.3, pitch + (ev.clientY - drag.y) * 0.006)); drag = { x: ev.clientX, y: ev.clientY }; });
  el.addEventListener("pointerup", () => { drag = null; });
  el.addEventListener("wheel", (ev) => { ev.preventDefault(); dist = Math.max(5, Math.min(80, dist * (1 + Math.sign(ev.deltaY) * 0.1))); }, { passive: false });

  const resize = () => {
    const w = host.clientWidth || 400, h = host.clientHeight || 400;
    renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix();
  };
  const ro = typeof ResizeObserver !== "undefined" ? new ResizeObserver(resize) : null;
  ro?.observe(host); resize();

  const rootAt = (time: number): C.CF => {
    const base = entry && rigChoice === "Original" ? C.floorRoot(entry) : C.cf(0, C.ROOT_HEIGHT, 0);
    const lift = motion==="jump" ? 2.25*Math.max(0,Math.sin(time*3)) : motion==="walk" ? -.095*Math.abs(Math.sin(time*5.6)) : .045*Math.sin(time*1.6);
    return C.mul(base,C.cf(motion==="walk"?1.6*Math.sin(time*2):0,lift,0));
  };

  const reaperURL = opts.assetBase + "assets/auras/reaper_v1.png";
  let reaperLoad: Promise<void> | undefined;
  const panels: THREE.Mesh<THREE.PlaneGeometry, THREE.MeshBasicMaterial>[] = [];
  function drawReaper(frame: C.Frame) {
    const texture = loaded.get(reaperURL);
    if (!frame.reaper || !texture) {
      for (const panel of panels) panel.visible = false;
      return;
    }
    frame.reaper.forEach((p, i) => {
      let panel = panels[i];
      if (!panel) {
        const [x, y, w, h] = [[0, 0, 156, 688], [156, 0, 158, 688], [314, 0, 182, 688], [0, 688, 316, 334]][p.section];
        const plane = new THREE.PlaneGeometry();
        const uv = plane.attributes.uv;
        for (let v = 0; v < uv.count; v++) {
          uv.setXY(v, (x + w * uv.getX(v)) / 1024, 1 - (y + h * (1 - uv.getY(v))) / 1024);
        }
        panel = new THREE.Mesh(plane, new THREE.MeshBasicMaterial({ map: texture, alphaTest: 0.35, side: THREE.DoubleSide }));
        panels.push(panel);
        group.add(panel);
      }
      panel.material.map = texture;
      panel.visible = true;
      setCF(panel, p.cf, p.size);
    });
  }

  function draw(dt: number) {
    if (!entry || !current) return;
    const root = rootAt(t);
    const { body, boxes } = C.rigFor(entry, rigChoice === "R15" ? "R15" : "R6", root, rigChoice === "Original");
    const bones=C.poseRig(entry,{body,boxes},t,motion);
    const frame = current.step(t, dt, body, [camera.position.x, camera.position.y, camera.position.z]);
    frame.prims.push(...bones);
    drawReaper(frame);
    // rig
    boxes.forEach((b, i) => {
      let m = rigPool[i];
      if (!m) { m = new THREE.Mesh(geos.block, new THREE.MeshStandardMaterial({ roughness: 0.8 })); rigPool.push(m); group.add(m); }
      m.visible = true;
      m.geometry=b.n==="Head"?head:rounded;
      const mat = m.material as THREE.MeshStandardMaterial;
      mat.color.copy(color(b.color));
      mat.emissive.copy(frame.highlight ? color(frame.highlight.color).multiplyScalar(0.35) : new THREE.Color(0));
      setCF(m, b.cf, b.size);
    });
    for (let i = boxes.length; i < rigPool.length; i++) rigPool[i].visible = false;
    // prims
    frame.prims.forEach((p, i) => {
      let m = primPool[i];
      if (!m) { m = new THREE.Mesh(geos.block, new THREE.MeshStandardMaterial()); primPool.push(m); group.add(m); }
      m.visible = p.alpha < 0.999;
      m.geometry = geos[p.shape];
      const neon = p.neon || p.forcefield;
      if (neon && !(m.material instanceof THREE.MeshBasicMaterial)) { (m.material as THREE.Material).dispose(); m.material = new THREE.MeshBasicMaterial(); }
      if (!neon && !(m.material instanceof THREE.MeshStandardMaterial)) { (m.material as THREE.Material).dispose(); m.material = new THREE.MeshStandardMaterial({ roughness: 0.7 }); }
      const mat = m.material as THREE.MeshBasicMaterial | THREE.MeshStandardMaterial;
      const c = color(p.color);
      mat.color.copy(neon ? c.multiplyScalar(1.25) : c);
      const alpha = p.forcefield ? Math.min(1, 0.25 + p.alpha * 0.6) : p.alpha;
      mat.transparent = alpha > 0.01; mat.opacity = 1 - alpha; mat.depthWrite = alpha < 0.3;
      mat.blending = neon && alpha > 0.3 ? THREE.AdditiveBlending : THREE.NormalBlending;
      if (p.forcefield) (mat as THREE.MeshBasicMaterial).wireframe = true; else (mat as THREE.MeshBasicMaterial).wireframe = false;
      setCF(m, p.cf, p.size);
    });
    for (let i = frame.prims.length; i < primPool.length; i++) primPool[i].visible = false;
    // particles
    const live = new Set<C.EmitterSim>();
    let count = 0;
    for (const e of frame.emitters) {
      live.add(e.sim);
      let pm = pmeshes.get(e.sim);
      if (!pm) { pm = new ParticleMesh(e.sim.max, texFor(e.texture)); pmeshes.set(e.sim, pm); group.add(pm.mesh); }
      const tex = texFor(e.texture);
      if (pm.mat.uniforms.uTex.value !== tex) pm.mat.uniforms.uTex.value = tex;
      const P = e.sim.props;
      pm.mat.uniforms.uMode.value = P.Orientation ?? 0;
      pm.mat.uniforms.uLight.value = Math.max(0, Math.min(1, P.LightEmission ?? 0));
      let n = 0;
      // a picture Roblox did not give: the faint dot at the emitter's own brightness would wash the view white
      const dim = tex === drawn.missing ? 0.6 / Math.max(1, P.Brightness ?? 1) : 1;
      for (const q of e.sim.parts) {
        if (n >= pm.cap) break;
        const L = e.sim.look(q, e.frame);
        if (L.size <= 0 || L.rgba[3] <= 0.003) continue;
        if (dim !== 1) { L.rgba[0] *= dim; L.rgba[1] *= dim; L.rgba[2] *= dim; }
        pm.pos.set(L.p, n * 3); pm.col.set(L.rgba, n * 4); pm.misc.set([L.size, L.rot, L.frame], n * 3); pm.axis.set(L.v, n * 3);
        pm.mat.uniforms.uGrid.value = L.grid;
        n++;
      }
      pm.mesh.count = n; count += n;
      for (const k of ["iPos", "iColor", "iMisc", "iAxis"]) (pm.geo.getAttribute(k) as THREE.BufferAttribute).needsUpdate = true;
    }
    for (const [sim, pm] of pmeshes) if (!live.has(sim)) { group.remove(pm.mesh); pm.dispose(); pmeshes.delete(sim); }
    // beams: a curved ribbon turned to the camera
    frame.beams.forEach((b, i) => {
      let m = beamPool[i];
      if (!m) {
        m = new THREE.Mesh(new THREE.BufferGeometry(), new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, side: THREE.DoubleSide, vertexColors: true }));
        beamPool.push(m); group.add(m);
      }
      m.visible = true;
      ribbonBeam(m, b, camera.position);
      const mat = m.material as THREE.MeshBasicMaterial;
      const tex = texFor(b.props.Texture || "");
      if (mat.map !== tex) { mat.map = tex; mat.needsUpdate = true; }
      mat.blending = (b.props.LightEmission ?? 0) > 0.5 ? THREE.AdditiveBlending : THREE.NormalBlending;
    });
    for (let i = frame.beams.length; i < beamPool.length; i++) beamPool[i].visible = false;
    // trails: the last Lifetime seconds of the two attachments' places
    frame.trails.forEach((tr, i) => {
      let h = trailHist.get(tr.key);
      if (!h) { h = []; trailHist.set(tr.key, h); }
      const life = tr.props.Lifetime ?? 1;
      h.unshift({ a: tr.a, b: tr.b, t });
      while (h.length > 2 && t - h[h.length - 1].t > life) h.pop();
      let m = trailPool[i];
      if (!m) {
        m = new THREE.Mesh(new THREE.BufferGeometry(), new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, side: THREE.DoubleSide, vertexColors: true, blending: THREE.AdditiveBlending }));
        trailPool.push(m); group.add(m);
      }
      m.visible = h.length > 1;
      ribbonTrail(m, h, t, life, tr.props);
    });
    for (let i = frame.trails.length; i < trailPool.length; i++) trailPool[i].visible = false;
    // lights: a soft glow where each PointLight is
    frame.lights.slice(0, 24).forEach((l, i) => {
      let s = glowPool[i];
      if (!s) { s = new THREE.Sprite(new THREE.SpriteMaterial({ map: (drawn.glow ||= DRAWN.glow()), blending: THREE.AdditiveBlending, depthWrite: false, transparent: true })); glowPool.push(s); group.add(s); }
      s.visible = true;
      s.position.set(l.p[0], l.p[1], l.p[2]);
      const r = Math.min(12, l.range * 0.45);
      s.scale.set(r, r, r);
      (s.material as THREE.SpriteMaterial).color.copy(color(l.color)).multiplyScalar(Math.min(1, 0.12 * l.brightness));
    });
    for (let i = Math.min(24, frame.lights.length); i < glowPool.length; i++) glowPool[i].visible = false;
    // the rarity auras' floating name + odds (their BillboardGui)
    if (frame.label) {
      const v = new THREE.Vector3(...frame.label.p).project(camera);
      const w = host.clientWidth, hh = host.clientHeight;
      label.style.display = v.z < 1 ? "block" : "none";
      label.style.left = ((v.x + 1) / 2 * w) + "px"; label.style.top = ((1 - v.y) / 2 * hh) + "px";
      const c = frame.label.color;
      label.innerHTML = `<div style="color:rgb(${c.map(Math.round).join(",")})">${escapeHtml(frame.label.text)}</div><div style="font-size:11px;color:#fff;font-weight:700">${escapeHtml(frame.label.sub)}</div>`;
    } else label.style.display = "none";
    info = { particles: count, prims: frame.prims.length + (frame.reaper?.length || 0), missingTextures: missing };
  }

  function ribbonBeam(m: THREE.Mesh, b: C.BeamDraw, eye: THREE.Vector3) {
    const p = b.props, segs = Math.max(2, Math.min(32, p.Segments ?? 10));
    const a0 = C.pos(b.a), a1 = C.pos(b.b);
    const ax0 = C.vec(b.a, [1, 0, 0]), ax1 = C.vec(b.b, [1, 0, 0]);
    const c0 = p.CurveSize0 ?? 0, c1 = p.CurveSize1 ?? 0;
    const P1: C.V3 = [a0[0] + ax0[0] * c0, a0[1] + ax0[1] * c0, a0[2] + ax0[2] * c0], P2: C.V3 = [a1[0] - ax1[0] * c1, a1[1] - ax1[1] * c1, a1[2] - ax1[2] * c1];
    const bez = (k: number): C.V3 => { const u = 1 - k; return [0, 1, 2].map((i) => u * u * u * a0[i] + 3 * u * u * k * P1[i] + 3 * u * k * k * P2[i] + k * k * k * a1[i]) as C.V3; };
    const verts: number[] = [], cols: number[] = [], uvs: number[] = [], idx: number[] = [];
    const repeat = (p.TextureMode ?? 0) === 0 ? 1 : Math.max(1, Math.hypot(a1[0] - a0[0], a1[1] - a0[1], a1[2] - a0[2]) / Math.max(0.1, p.TextureLength ?? 1));
    for (let i = 0; i <= segs; i++) {
      const k = i / segs, q = bez(k), q2 = bez(Math.min(1, k + 0.01)), q1 = bez(Math.max(0, k - 0.01));
      const tan = new THREE.Vector3(q2[0] - q1[0], q2[1] - q1[1], q2[2] - q1[2]).normalize();
      const toEye = new THREE.Vector3(eye.x - q[0], eye.y - q[1], eye.z - q[2]).normalize();
      const side = new THREE.Vector3().crossVectors(tan, toEye).normalize();
      const w = ((p.Width0 ?? 1) + ((p.Width1 ?? 1) - (p.Width0 ?? 1)) * k) / 2;
      verts.push(q[0] + side.x * w, q[1] + side.y * w, q[2] + side.z * w, q[0] - side.x * w, q[1] - side.y * w, q[2] - side.z * w);
      const c = C.colAt(p.Color, k), a = 1 - C.numAt(p.Transparency, k), br = p.Brightness ?? 1;
      for (let s = 0; s < 2; s++) cols.push(c[0] * br * a, c[1] * br * a, c[2] * br * a, a);
      const u = k * repeat - (p.TextureSpeed ?? 0) * t;
      uvs.push(u, 1, u, 0);
      if (i < segs) { const o = i * 2; idx.push(o, o + 1, o + 2, o + 1, o + 3, o + 2); }
    }
    const g = m.geometry as THREE.BufferGeometry;
    g.setAttribute("position", new THREE.Float32BufferAttribute(verts, 3));
    g.setAttribute("color", new THREE.Float32BufferAttribute(cols, 4));
    g.setAttribute("uv", new THREE.Float32BufferAttribute(uvs, 2));
    g.setIndex(idx);
    if (m.material instanceof THREE.MeshBasicMaterial) { m.material.map?.wrapS !== undefined && (m.material.map!.wrapS = THREE.RepeatWrapping); }
  }
  function ribbonTrail(m: THREE.Mesh, h: { a: C.V3; b: C.V3; t: number }[], now: number, life: number, p: Record<string, any>) {
    const verts: number[] = [], cols: number[] = [], idx: number[] = [];
    h.forEach((s, i) => {
      const k = Math.min(1, (now - s.t) / life);
      verts.push(...s.a, ...s.b);
      const c = C.colAt(p.Color, k), a = 1 - C.numAt(p.Transparency, k);
      for (let j = 0; j < 2; j++) cols.push(c[0] * a, c[1] * a, c[2] * a, a);
      if (i < h.length - 1) { const o = i * 2; idx.push(o, o + 1, o + 2, o + 1, o + 3, o + 2); }
    });
    const g = m.geometry as THREE.BufferGeometry;
    g.setAttribute("position", new THREE.Float32BufferAttribute(verts, 3));
    g.setAttribute("color", new THREE.Float32BufferAttribute(cols, 4));
    g.setIndex(idx);
  }

  const loop = () => {
    raf = requestAnimationFrame(loop);
    const now = performance.now(), dt = Math.min(0.05, (now - last) / 1000);
    last = now; t += dt;
    placeCamera();
    draw(dt);
    renderer.render(scene, camera);
  };
  if (!opts.still) loop();

  const packs = new Map<string, Promise<any>>();
  async function ready(e: C.CatalogEntry): Promise<C.Aura | null> {
    if (e.id === "reaper") {
      reaperLoad ||= loader.loadAsync(reaperURL).then((texture) => {
        texture.colorSpace = THREE.SRGBColorSpace;
        if(disposed)texture.dispose();else loaded.set(reaperURL, texture);
      }).catch(() => { missing++; reaperLoad = undefined; });
      await reaperLoad;
    }
    if (e.kind === "vfx" && !e.fx && e.file) {
      if (!packs.has(e.file)) packs.set(e.file, fetch(opts.assetBase + "assets/vfx/" + e.file).then((r) => r.json()));
      const pack = await packs.get(e.file)!.catch(() => null);
      e.fx = pack ? C.fxFromPack(pack, e.id) || undefined : undefined;
    }
    return C.auraFor(e, tint, opts.assetBase);
  }
  function clear() {
    for (const [, pm] of pmeshes) { group.remove(pm.mesh); pm.dispose(); }
    pmeshes.clear(); trailHist.clear();
  }

  return {
    async show(e) {
      const id=++generation;
      const a = await ready(e);
      if(disposed||id!==generation)return;
      if(!a)throw new Error("Preview data unavailable for "+e.name);
      clear();
      entry = e; current = a; t = 0;
      // frame the whole aura: bigger rarity / vfx effects get more room
      dist = frameDist(e);
      target.set(0, e.id==="gothic_tomes"?6.8:e.kind === "rarity" && (e.odds || 0) > 100000 ? 6 : 3.5, 0);
    },
    setRig(r) { rigChoice = r; },
    setMotion(name) { motion=name; t=0; trailHist.clear(); },
    setColor(c) { tint = c; if (entry && entry.kind === "builtin") this.show(entry); },
    async snapshot(e, w, h, seconds = 2) {
      // a picture for a gallery tile: runs the aura `seconds` at 30 steps a second, then renders once
      const keep = { entry, current, t, dist, yaw };
      const a = await ready(e);
      if(!a||disposed) return "";
      motion=e.clips?.[0]?.name || (e.id==="trail"?"walk":"idle");
      clear(); entry = e; current = a; t = 0; yaw = 2.73;
      dist = frameDist(e);
      target.set(0,e.id==="gothic_tomes"?6.8:3.5,0);
      for (let i = 0; i < seconds * 30; i++) { t += 1 / 30; draw(1 / 30); }
      const size = new THREE.Vector2(); renderer.getSize(size);
      renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix(); placeCamera();
      renderer.render(scene, camera);
      const url = renderer.domElement.toDataURL("image/webp", 0.8);
      clear(); entry = keep.entry; current = keep.current; t = keep.t; dist = keep.dist; yaw = keep.yaw;
      renderer.setSize(size.x, size.y, false); resize();
      return url;
    },
    dispose() {
      disposed=true;
      cancelAnimationFrame(raf); ro?.disconnect(); clear();
      for (const panel of panels) { panel.geometry.dispose(); panel.material.dispose(); }
      for(const g of [...Object.values(geos),rounded,head])g.dispose();
      for(const texture of [...loaded.values(),...Object.values(drawn)])texture?.dispose();
      for(const obj of [...rigPool,...primPool,...glowPool,...beamPool,...trailPool]){
        obj.material.dispose();
        if(beamPool.includes(obj)||trailPool.includes(obj))obj.geometry.dispose();
      }
      renderer.dispose(); el.remove(); label.remove();
    },
    get info() { return info; },
  };
}
/** how far the camera stands: rarer rarity auras are bigger */
function frameDist(e: C.CatalogEntry) {
  if(e.id==="accurate_archangel")return 33;
  if (e.id === "reaper") return 20;
  return e.kind === "rarity" ? 15 + Math.min(20, Math.log10((e.odds || 1) + 1) * 1.8) : e.kind === "special" ? 24 : 16;
}
function escapeHtml(s: string) { return s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!)); }
