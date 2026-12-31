// عزم: thin wrapper around the TalktoFit 3D player (MIT, see LICENSES.txt)
import { ExercisePlayer } from '/home/claude/ext/ttf/web/src/player/index'
const tint = { ids: { value: null as any }, palette: { value: newPalette() }, on: { value: 0 } }
let p: any, cv: HTMLCanvasElement, tick: ((f: number, n: number) => void) | null = null, now = ''
function player(base: string) {
  if (p) return p
  cv = document.createElement('canvas')
  p = new ExercisePlayer(cv, { data: base, accent: 0xff3b30, onFrame: (f) => tick?.(f, p.frames) })
  p.controls.enableZoom = false
  const skin = p.skinMaterial.bind(p), compare = p.compare.bind(p)
  p.skinMaterial = (map: any) => { const m = skin(map), before = m.onBeforeCompile; m.onBeforeCompile = (s: any, r: any) => { before(s, r); tintShader(s, tint) }; return m }
  // A marked mistake has the body to itself.
  p.compare = (m: any, wrong?: boolean) => { tint.on.value = m ? 0 : 1; compare(m, wrong) }
  cv.style.touchAction = 'pan-y'   // up/down scrolls the sheet, sideways turns the figure
  return p
}
/** Puts the one shared canvas into `slot` and plays `id`. One WebGL context for the whole app. */
export async function show(slot: HTMLElement, base: string, id: string, colors: (string | null)[], onFrame?: (f: number, n: number) => void) {
  const q = player(base)
  tick = onFrame ?? null
  now = id
  cv.style.opacity = '0'
  slot.append(cv)
  const [ok, mask] = await Promise.all([q.load(id, 'male', []), loadMask(base)])
  if (ok && now === id) { tint.ids.value ??= maskTexture(mask); setPalette(tint.palette.value, colors); tint.on.value = 1; q.wake() }
  if (ok && now === id && cv.isConnected) { q.speed = 1; q.play(); q.resize(); cv.style.opacity = '1' }
  return ok ? q : null
}
export function stop() { if (p) { now = ''; tick = null; p.request?.abort(); p.pause(); p.clear(); cv.remove() } }

/* ---------- the muscle map: the same body, standing still ---------- */
import * as THREE from 'three'
interface Mask { side: number; data: Uint8Array }
let body: Promise<ArrayBuffer> | null = null, mask: Promise<Mask> | null = null
function loadBody(base: string) {
  body ??= fetch(base + '/body.bin').then((r) => { if (!r.ok) throw new Error('body ' + r.status); return r.arrayBuffer() })
  body.catch(() => { body = mask = null })
  return body
}
/** Which muscle every spot of the skin picture belongs to; 0 is none. Kept as run lengths behind the mesh. */
function loadMask(base: string) {
  mask ??= loadBody(base).then((buffer) => {
    const [n, m, k] = new Uint32Array(buffer, 0, 4); let o = 16 + n * 6 + m * 2 + k * 2 + m * 4
    const head = new DataView(buffer, o), side = head.getUint32(0, true), runs = head.getUint32(4, true); o += 8
    const long = new Uint16Array(buffer.slice(o, o + runs * 2)), what = new Uint8Array(buffer, o + runs * 2, runs), data = new Uint8Array(side * side)
    for (let i = 0, at = 0; i < runs; i++) { if (what[i]) data.fill(what[i], at, at + long[i]); at += long[i] }
    return { side, data }
  })
  mask.catch(() => (mask = null))
  return mask
}
function maskTexture(m: Mask) { const t = new THREE.DataTexture(m.data, m.side, m.side, THREE.RedFormat); t.needsUpdate = true; return t }
function newPalette() { const t = new THREE.DataTexture(new Uint8Array(64 * 4), 64, 1); t.needsUpdate = true; return t }
function setPalette(t: THREE.DataTexture, colors: (string | null)[]) {
  const d = t.image.data as Uint8Array
  d.fill(0)
  colors.forEach((c, i) => { if (c) { const v = parseInt(c.slice(1), 16), j = 4 * (i + 1); d[j] = v >> 16; d[j + 1] = (v >> 8) & 255; d[j + 2] = v & 255; d[j + 3] = 255 } })
  t.needsUpdate = true
}
/** Colours the muscles over the skin. */
function tintShader(s: any, u: typeof tint) {
  s.uniforms.ids = u.ids; s.uniforms.palette = u.palette; s.uniforms.tintOn = u.on
  s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
      uniform sampler2D ids; uniform sampler2D palette; uniform float tintOn;
      vec4 muscle(ivec2 p) { return texelFetch(palette, ivec2(int(texelFetch(ids, clamp(p, ivec2(0), textureSize(ids, 0) - 1), 0).r * 255.0 + 0.5), 0), 0); }
      vec4 muscleAt(vec2 uv) {                                   // blends the colours, never the numbers
        vec2 q = uv * vec2(textureSize(ids, 0)) - 0.5, f = fract(q); ivec2 i = ivec2(floor(q));
        return mix(mix(muscle(i), muscle(i + ivec2(1, 0)), f.x), mix(muscle(i + ivec2(0, 1)), muscle(i + ivec2(1, 1)), f.x), f.y); }`)
    .replace('#include <map_fragment>', `#include <map_fragment>
      if (tintOn > 0.5) { vec2 dx = dFdx(vMapUv) * 0.25, dy = dFdy(vMapUv) * 0.25;
        vec4 m = (muscleAt(vMapUv + dx + dy) + muscleAt(vMapUv + dx - dy) + muscleAt(vMapUv - dx + dy) + muscleAt(vMapUv - dx - dy)) * 0.25;
        float light = dot(texture2D(map, vMapUv).rgb, vec3(0.3, 0.59, 0.11));   // keeps the fibres visible under the colour
        vec3 c = m.rgb / max(m.a, 0.001); c *= c;                               // close to sRGB
        diffuseColor.rgb = mix(diffuseColor.rgb, c * (0.1 + 1.25 * light * light), m.a); }`)
}
/** Turns only through `face`: a finger on the body scrolls the page and a tap picks a muscle. */
export class BodyMap {
  readonly canvas = document.createElement('canvas')
  ready = false
  yaw = 0
  private renderer: THREE.WebGLRenderer
  private scene = new THREE.Scene()
  private camera = new THREE.PerspectiveCamera(8, 1, 1, 60)
  private geometry = new THREE.BufferGeometry()
  private position!: Float32Array; private uv!: Uint16Array; private index!: Uint16Array
  private mask!: Uint8Array; private side = 0
  private palette = newPalette()
  private faceOf: number[] = []
  private raf = 0
  private turn: { from: number; to: number; t: number } | null = null
  private last = 0
  constructor(readonly base: string, readonly regions: number, private onPick: (region: number) => void) {
    const c = this.canvas
    this.renderer = new THREE.WebGLRenderer({ canvas: c, antialias: true, alpha: true })
    this.renderer.setPixelRatio(Math.min(3, devicePixelRatio))
    this.scene.add(new THREE.HemisphereLight(0xffffff, 0x9aa6b4, 1.25))
    // The lights turn with the camera, so every side is lit the same.
    for (const [s, x, y, z] of [[2.3, -2.5, 4, 5], [0.7, 4, 1, 2]]) {
      const l = new THREE.DirectionalLight(0xffffff, s); l.position.set(x, y, z); this.camera.add(l); this.camera.add(l.target)
    }
    this.scene.add(this.camera)
    c.addEventListener('click', (e) => this.pick(e))
    new ResizeObserver(() => this.resize()).observe(c)
    document.addEventListener('visibilitychange', () => this.wake())
  }
  async load() {
    const [buffer, area, map] = await Promise.all([
      loadBody(this.base), loadMask(this.base),
      new THREE.TextureLoader().loadAsync(this.base + '/skins/male.jpg'),
    ])
    const [n, m, k, scale] = new Uint32Array(buffer, 0, 4)
    let o = 16
    const p = new Int16Array(buffer, o, n * 3); o += n * 6
    const weld = new Uint16Array(buffer, o, m); o += m * 2
    const index = (this.index = new Uint16Array(buffer, o, k)); o += k * 2
    const uv = (this.uv = new Uint16Array(buffer, o, m * 2)); o += m * 4
    this.mask = area.data; this.side = area.side
    // Normals of the seamless skin, so that no seam shows.
    const P = (this.position = new Float32Array(m * 3)), N = new Float32Array(m * 3), nor = new Float32Array(n * 3)
    for (let i = 0; i < m; i++) for (let j = 0; j < 3; j++) P[3 * i + j] = p[3 * weld[i] + j] / scale
    const a = new THREE.Vector3(), b = new THREE.Vector3(), c = new THREE.Vector3(), sum = Array.from({ length: this.regions + 1 }, () => [0, 0])
    for (let i = 0; i < k; i += 3) {
      a.fromArray(P, 3 * index[i]); b.fromArray(P, 3 * index[i + 1]); c.fromArray(P, 3 * index[i + 2])
      const x = a.x + b.x + c.x
      b.sub(a); c.sub(a); b.cross(c)
      for (let j = 0; j < 3; j++) { const v = 3 * weld[index[i + j]]; nor[v] += b.x; nor[v + 1] += b.y; nor[v + 2] += b.z }
      const s = sum[this.at(i, 1 / 3, 1 / 3)]
      s[0] += x > 0 ? b.x : -b.x; s[1] += b.z
    }
    this.faceOf = sum.map((s) => Math.atan2(s[0], s[1]))
    for (let i = 0; i < m; i++) { const v = 3 * weld[i], l = Math.hypot(nor[v], nor[v + 1], nor[v + 2]) || 1; for (let j = 0; j < 3; j++) N[3 * i + j] = nor[v + j] / l }
    const g = this.geometry
    g.setAttribute('position', new THREE.BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.BufferAttribute(N, 3))
    g.setAttribute('uv', new THREE.BufferAttribute(uv, 2, true)); g.setIndex(new THREE.BufferAttribute(index, 1))
    map.colorSpace = THREE.SRGBColorSpace; map.flipY = false; map.anisotropy = 8; map.needsUpdate = true
    const mat = new THREE.MeshStandardMaterial({ map, color: 0xd3dce6, roughness: 0.62, side: THREE.DoubleSide })
    const look = { ids: { value: maskTexture(area) }, palette: { value: this.palette }, on: { value: 1 } }
    mat.onBeforeCompile = (s) => tintShader(s, look)
    this.scene.add(new THREE.Mesh(g, mat))
    this.ready = true
    this.resize()
  }
  private at(face: number, v: number, w: number) {
    const { uv, index, side } = this, u = 1 - v - w, [a, b, c] = [2 * index[face], 2 * index[face + 1], 2 * index[face + 2]]
    const x = (uv[a] * u + uv[b] * v + uv[c] * w) / 65535, y = (uv[a + 1] * u + uv[b + 1] * v + uv[c + 1] * w) / 65535
    return this.mask[Math.min(side - 1, Math.floor(y * side)) * side + Math.min(side - 1, Math.floor(x * side))]
  }
  /** One colour per region (index 0 is region 1). `null` leaves the muscle in the body's own colour. */
  paint(colors: (string | null)[]) {
    if (!this.ready) return
    setPalette(this.palette, colors)
    this.wake()
  }
  /** Turns to an angle around the body: 0 front, PI back. */
  face(yaw: number) {
    const from = this.yaw, to = from + Math.atan2(Math.sin(yaw - from), Math.cos(yaw - from))
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) { this.turn = null; this.yaw = yaw } else this.turn = { from, to, t: 0 }
    this.wake()
  }
  /** The side from which a muscle is seen best: front, side or back. */
  best(regions: number[]) {
    const f = Math.abs(this.faceOf[regions[0]] ?? 0)
    return f < 1.05 ? 0 : f > 1.95 ? Math.PI : Math.PI / 2
  }
  resize() {
    const w = this.canvas.clientWidth, h = this.canvas.clientHeight
    if (!w || !h) return
    this.renderer.setSize(w, h, false)
    this.camera.aspect = w / h; this.camera.updateProjectionMatrix()
    this.wake()
  }
  wake() { if (!this.raf && this.ready && this.canvas.isConnected && !document.hidden) { this.last = 0; this.raf = requestAnimationFrame((t) => this.tick(t)) } }
  private tick(t: number) {
    this.raf = 0
    const dt = this.last ? Math.min(0.05, (t - this.last) / 1000) : 0.016
    this.last = t
    const m = this.turn
    if (m) { m.t = Math.min(1, m.t + dt / 0.6); this.yaw = m.from + (m.to - m.from) * m.t * m.t * (3 - 2 * m.t); if (m.t === 1) this.turn = null }
    const half = Math.tan(THREE.MathUtils.degToRad(this.camera.fov / 2)), d = Math.max(0.95 / half, 0.58 / (half * this.camera.aspect))
    this.camera.position.set(Math.sin(this.yaw) * d, 0.91 + d * 0.02, Math.cos(this.yaw) * d); this.camera.lookAt(0, 0.91, 0)
    this.renderer.render(this.scene, this.camera)
    if (this.turn && this.canvas.isConnected) this.raf = requestAnimationFrame((x) => this.tick(x))
  }
  private pick(e: MouseEvent) {
    if (!this.ready) return
    this.camera.updateMatrixWorld()
    const box = this.canvas.getBoundingClientRect(), ray = new THREE.Raycaster(), P = this.position, ix = this.index
    const [a, b, c, hit, w] = [0, 0, 0, 0, 0].map(() => new THREE.Vector3())
    // A finger is wide: when the exact point is no muscle, look close around it.
    for (const [dx, dy] of [[0, 0], [6, 0], [-6, 0], [0, 6], [0, -6]]) {
      ray.setFromCamera(new THREE.Vector2(((e.clientX + dx - box.left) / box.width) * 2 - 1, 1 - ((e.clientY + dy - box.top) / box.height) * 2), this.camera)
      let near = Infinity, r = 0
      for (let i = 0; i < ix.length; i += 3) {
        a.fromArray(P, 3 * ix[i]); b.fromArray(P, 3 * ix[i + 1]); c.fromArray(P, 3 * ix[i + 2])
        if (!ray.ray.intersectTriangle(a, b, c, false, hit)) continue
        const d = hit.distanceTo(ray.ray.origin)
        if (d < near) { near = d; THREE.Triangle.getBarycoord(hit, a, b, c, w); r = this.at(i, w.y, w.z) }
      }
      if (r) return this.onPick(r)
    }
    this.onPick(0)
  }
}
