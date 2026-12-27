// Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
// Smoke, fog and the beams of lights, drawn over the game's picture where they are in its world. client.luau says each frame where the camera is and
// what there is (air.luau). Every puff is worked out from the time of the clip alone: the same moment always looks the same, forwards, backwards and
// slowly. What is in front of it comes as distances at places all over the picture, and as the people who stand there.
const Air = (() => {
  const PEOPLE = 10, MOST = 900, PARTS = 13; // numbers of a corner: place 3, uv 2, noise 3, colour 4, plain 1
  const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
  const rnd = (n, i, c, k) => { let h = Math.imul(n * 7919 + i * 104729 + c * 1299709 + k * 15485863, 2654435761) >>> 0; h ^= h >>> 15; h = Math.imul(h, 2246822519) >>> 0; h ^= h >>> 13; return (h >>> 0) / 4294967296; };
  const nums = (x) => (Array.isArray(x) ? x : []);

  // The camera's own axes, as the game turns it: heading, then pitch, then roll.
  function axes(c) {
    const h = (c.heading * Math.PI) / 180, p = (c.pitch * Math.PI) / 180, r = ((c.roll || 0) * Math.PI) / 180;
    const a = [-Math.sin(h) * Math.cos(p), Math.cos(h) * Math.cos(p), Math.sin(p)], rx = [Math.cos(h), Math.sin(h), 0];
    const u = [rx[1] * a[2] - rx[2] * a[1], rx[2] * a[0] - rx[0] * a[2], rx[0] * a[1] - rx[1] * a[0]];
    const cr = Math.cos(r), sr = Math.sin(r);
    return { a, r: rx.map((v, i) => v * cr - u[i] * sr), u: u.map((v, i) => v * cr + rx[i] * sr), half: Math.tan((c.fov * Math.PI) / 360) };
  }
  const into = (A, c, x, y, z) => { const d = [x - c.x, y - c.y, z - c.z], dot = (v) => d[0] * v[0] + d[1] * v[1] + d[2] * v[2]; return [dot(A.r), dot(A.u), dot(A.a)]; };

  // All puffs of now: {x, y, z (from the camera: right, up, ahead), size, turn, seed, r, g, b, a, plain}, the furthest first.
  function puffs(d, wide) {
    const A = axes(d.cam), out = [], t = d.t + (d.idle || 0), lights = nums(d.lights);
    const lit = (rgb, x, y, z) => {
      const c = rgb.map((v) => v * (d.day ?? 1));
      for (const l of lights) {
        const f = (l[6] || 0) / (1 + (((x - l[0]) ** 2 + (y - l[1]) ** 2 + (z - l[2]) ** 2) / Math.max(1, l[7] * l[7])) * 5);
        for (let i = 0; i < 3; i++) c[i] += rgb[i] * l[3 + i] * f;
      }
      return c.map((v) => Math.min(1, v));
    };
    const add = (x, y, z, size, turn, seed, rgb, a, plain) => {
      const v = into(A, d.cam, x, y, z);
      if (v[2] < 0.25 || a < 0.004) return;
      const out_ = size + 0.1, h = v[2] * A.half;
      if (Math.abs(v[0]) - out_ > h * wide || Math.abs(v[1]) - out_ > h) return;
      a *= smooth(0.25, plain ? 0.8 : 1 + size, v[2]); // not a wall in one's face
      out.push({ x: v[0], y: v[1], z: v[2], size, turn, seed, rgb, a, plain: plain ? 1 : 0 });
    };
    for (const e of nums(d.list)) {
      const path = nums(e.at), steps = path.length / 3 - 1;
      let long = 0; for (let i = 3; i + 2 < path.length; i++) if (i % 3 === 0) long += Math.hypot(path[i] - path[i - 3], path[i + 1] - path[i - 2], path[i + 2] - path[i - 1]);
      const many = Math.round(((e.low ? 16 : 14) + e.amount * (e.low ? 46 : 52)) * (steps > 0 ? 1 + 1.6 * smooth(4, 30, long) : 1)); // a long trail has no holes
      for (let i = 0; i < many; i++) {
        const turns = t / e.life + i / many + rnd(e.n, i, 0, 9) * (0.6 / many), cyc = Math.floor(turns), a = turns - cyc;
        const born = d.t - a * e.life;
        if ((e.from != null && born < e.from) || (e.till != null && born > e.till)) continue;
        const R = (k) => rnd(e.n, i, cyc, k), ang = R(1) * Math.PI * 2, far = Math.sqrt(R(2)), s = steps > 0 ? a * steps : 0, j = Math.min(steps > 0 ? steps - 1 : 0, Math.floor(s)), f = s - j;
        const at = (k) => (steps > 0 ? path[j * 3 + k] * (1 - f) + path[j * 3 + 3 + k] * f : path[k]);
        const wide_ = e.low ? far * e.wide * (0.35 + 0.65 * a) : far * e.wide * (0.12 + 0.88 * a);
        const size = e.low ? e.size * (0.7 + 0.5 * R(3)) * (1 + 0.6 * a) : (e.size + e.wide * 0.8 * a) * (0.75 + 0.5 * R(3));
        const up = e.low ? size * 0.35 + e.high * (0.1 + 0.8 * R(4)) * (0.4 + 0.6 * a) : e.high * Math.pow(a, 0.8) * (0.75 + 0.45 * R(4)) + size * 0.3;
        const sway = Math.sin(t * 0.6 + R(5) * 6.28) * 0.14 * size, blow = a * e.life * (e.low ? 0.6 : 0.5 + 0.7 * a);
        const x = at(0) + Math.cos(ang) * wide_ + e.wx * blow + sway, y = at(1) + Math.sin(ang) * wide_ + e.wy * blow, z = at(2) + up;
        const seen = smooth(0, e.low ? 0.25 : 0.1, a) * (1 - smooth(e.low ? 0.6 : 0.45, 1, a));
        const tone = 0.86 + 0.24 * R(6);
        add(x, y, z, size, R(7) * 6.28 + (R(8) - 0.5) * t * 0.25, R(8), lit(nums(e.rgb).map((v) => v * tone), x, y, z), seen * e.thin * (0.55 + 0.65 * e.amount), false);
      }
    }
    for (const b of nums(d.beams)) {
      const [x, y, z, dx, dy, dz, far, width, r, g, bl, much] = b, k = Math.tan((width * Math.PI) / 360), n = 30;
      for (let i = 0; i < n; i++) {
        const u = (i + 0.5) / n, l = far * Math.pow(u, 1.5);
        add(x + dx * l, y + dy * l, z + dz * l, Math.max(0.1, l * k * 1.35 + 0.06), 0, 0, [r, g, bl], much * (0.02 + 0.2 * (1 - u) ** 1.5) * smooth(0, 0.03, u), true);
      }
    }
    out.sort((p, q) => q.z - p.z);
    return { A, all: out.slice(Math.max(0, out.length - MOST)) };
  }

  // Clouds that go on without a seam, 256 x 256.
  function clouds() {
    const N = 256, out = new Uint8Array(N * N);
    const layer = (per, k) => { const v = Array.from({ length: per * per }, (_, i) => rnd(k, i, 1, 3)); return (x, y) => {
      const X = (x / N) * per, Y = (y / N) * per, i = Math.floor(X), j = Math.floor(Y), f = X - i, g = Y - j, s = f * f * (3 - 2 * f), t = g * g * (3 - 2 * g), at = (a, b) => v[((b + per) % per) * per + ((a + per) % per)];
      return (at(i, j) * (1 - s) + at(i + 1, j) * s) * (1 - t) + (at(i, j + 1) * (1 - s) + at(i + 1, j + 1) * s) * t; }; };
    const L = [[layer(4, 1), 0.5], [layer(9, 2), 0.27], [layer(19, 3), 0.15], [layer(41, 4), 0.08]];
    for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) out[y * N + x] = Math.max(0, Math.min(255, (L.reduce((s, [f, w]) => s + f(x, y) * w, 0) - 0.22) * 1.75 * 255));
    return out;
  }

  const HEAD = `precision highp float; uniform sampler2D far, cloud; uniform vec4 folk[${PEOPLE}]; uniform vec3 up; uniform vec2 room;
    float seen(vec2 s) { float e = min(texture2D(far, s).r, .9995); return 10. * e / (1. - e); }
    // How much of this line of sight ends at somebody, no further away than "deep" (0 to 1).
    float body(vec3 way, float deep) { float all = 0.;
      for (int i = 0; i < ${PEOPLE}; i++) { vec4 p = folk[i]; if (p.w > 0. && p.z > .2) {
        vec3 d = way * p.z - p.xyz; float l = dot(d, up), w = length(d - up * l), q = w / .31, h = l / .95; q = q * q + h * h * h * h;
        all = max(all, (1. - smoothstep(.75, 1.3, q)) * smoothstep(-.35, .35, deep - p.z)); } }
      return all; }
    float who(vec3 way, float deep) { for (int i = 0; i < ${PEOPLE}; i++) { vec4 p = folk[i]; if (p.w > 0. && p.z > .2 && p.z < deep) {
        vec3 d = way * p.z - p.xyz; float l = dot(d, up), w = length(d - up * l) / .31, h = l / .95; deep = mix(deep, p.z, 1. - smoothstep(.75, 1.3, w * w + h * h * h * h)); } }
      return deep; }\n`;
  const PUFF_V = `attribute vec3 at; attribute vec2 uv; attribute vec3 noise; attribute vec4 rgba; attribute float plain; uniform vec2 lens;
    varying vec3 v; varying vec2 q; varying vec3 n; varying vec4 c; varying float k; varying float s;
    void main() { v = at; q = uv; n = noise; c = rgba; k = plain; s = noise.z; gl_Position = vec4(at.x / lens.x, at.y / lens.y, 0., at.z); }`;
  const PUFF_F = HEAD + `varying vec3 v; varying vec2 q; varying vec3 n; varying vec4 c; varying float k; varying float s;
    void main() { float r = length(q); if (r > 1.) discard; float b = 1. - r; b = b * b * (3. - 2. * b);
      float cs = cos(n.x), sn = sin(n.x); vec2 w = vec2(q.x * cs - q.y * sn, q.x * sn + q.y * cs);
      float m = texture2D(cloud, w * .21 + n.y * vec2(7.3, 3.1)).r * .7 + texture2D(cloud, w * .55 + n.y * vec2(1.7, 9.2)).r * .3;
      float a = mix(smoothstep(.1, .95, b * (.45 + 1.1 * m)), exp(-r * r * 3.5) * (1. - r * r), k);
      float g = seen(gl_FragCoord.xy / room), soft = mix(clamp(s * .8, .35, 3.), .5, k);
      a *= smoothstep(-soft * .25, soft * .75, g - v.z) * (1. - body(v / v.z, v.z)) * c.a;
      vec3 rgb = c.rgb * mix(.82 + .2 * q.y + .32 * (m - .5), 1., k); gl_FragColor = vec4(clamp(rgb, 0., 1.) * a, a); }`;
  const FOG_V = `attribute vec2 at; uniform vec2 lens; varying vec3 v; void main() { v = vec3(at * lens, 1.); gl_Position = vec4(at, 0., 1.); }`;
  const FOG_F = HEAD + `varying vec3 v; uniform vec4 fog; uniform vec4 how; uniform vec3 mx, my, mz;
    void main() { float g = who(v, seen(gl_FragCoord.xy / room)); float d = min(g, 4000.) * length(v);
      vec3 w = vec3(dot(v, mx), dot(v, my), dot(v, mz)); vec2 s = w.xy / max(.25, abs(w.z) + .35);
      float m = texture2D(cloud, s * .07 + how.w * vec2(.004, .0025)).r * .6 + texture2D(cloud, s * .17 - how.w * vec2(.006, .001)).r * .4;
      float a = 1. - exp(-max(0., d - how.x) / how.y); a *= fog.a * (.78 + .44 * m); a *= mix(1., .55, smoothstep(.05, .8, w.z / length(v)));
      a = clamp(a, 0., .97); gl_FragColor = vec4(fog.rgb * (.92 + .16 * m) * a, a); }`;

  // Tubes of light: a bright core with a glow around it, as far from the line between its ends as it is on the picture.
  const BAR_V = `attribute vec2 p; attribute vec4 ab, size; attribute vec2 deep; attribute vec4 rgba; uniform vec2 lens; varying vec2 s; varying vec4 e, w; varying vec2 z; varying vec4 c;
    void main() { s = p; e = ab; w = size; z = deep; c = rgba; gl_Position = vec4(p.x * lens.y / lens.x, p.y, 0., 1.); }`;
  const BAR_F = HEAD + `uniform vec2 lens; varying vec2 s; varying vec4 e, w; varying vec2 z; varying vec4 c;
    void main() { vec2 d = e.zw - e.xy; float t = clamp(dot(s - e.xy, d) / max(dot(d, d), 1e-7), 0., 1.), l = length(s - e.xy - d * t);
      float r = mix(w.x, w.z, t), g = mix(w.y, w.w, t), deep = 1. / mix(1. / z.x, 1. / z.y, t);
      float core = 1. - smoothstep(r * .7, r * 1.3, l), glow = (exp(-max(l - r, 0.) / g * 7.) * .85 + exp(-max(l - r, 0.) / g * 2.4) * .4) * (1. - smoothstep(.6, 1., l / g));
      vec3 rgb = mix(c.rgb * glow, mix(c.rgb, vec3(1.), .72), core) * mix(c.a, min(1., c.a * 1.5), core);
      rgb *= smoothstep(-.75 - deep * .05, -.3 - deep * .03, seen(gl_FragCoord.xy / room) - deep) * (1. - body(vec3(s * lens.y, 1.), deep));
      gl_FragColor = vec4(rgb, max(rgb.r, max(rgb.g, rgb.b))); }`;

  // The tubes as pieces on the picture: {a, b (in half heights), their thickness and glow, how far ahead, colour, brightness}.
  function tubes(d, A, h) {
    const out = [], fog = d.fog?.much ?? 0;
    const piece = (p, q, rad, r, g, b, much) => {
      let a = into(A, d.cam, ...p), c = into(A, d.cam, ...q); const near = 0.12;
      if (a[2] < near && c[2] < near) return;
      if (a[2] < near || c[2] < near) { const f = (near - a[2]) / (c[2] - a[2]), m = a.map((v, i) => v + (c[i] - v) * f); if (a[2] < near) a = m; else c = m; }
      const at = (v) => [v[0] / v[2] / A.half, v[1] / v[2] / A.half], wide = (v) => [Math.max((rad / v[2]) / A.half, 1.3 / h), Math.max((rad * 4 + 0.4 * (1 + 2.2 * fog)) / v[2] / A.half, 8 / h)];
      out.push({ a: at(a), b: at(c), w: [...wide(a), ...wide(c)], z: [a[2], c[2]], c: [r, g, b, much] });
    };
    for (const b of nums(d.bars)) {
      if (b.length === 11) piece(b.slice(0, 3), b.slice(3, 6), ...b.slice(6));
      else if (b.length === 14) { const n = 28, at = (i) => { const w = (i / n) * Math.PI * 2, x = Math.cos(w), y = Math.sin(w); return [0, 1, 2].map((k) => b[k] + b[3 + k] * x + b[6 + k] * y); }; for (let i = 0; i < n; i++) piece(at(i), at(i + 1), ...b.slice(9)); }
    }
    return out;
  }

  let L, B, lines, cv, gl, P, F, buf, tri, depth, noise, flat, cells = null, size = [0, 0], data = new Float32Array(0), last = null;
  function make(vs, fs) {
    const p = gl.createProgram();
    for (const [k, s] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) { const x = gl.createShader(k); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(x)); gl.attachShader(p, x); }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p));
    const u = {}; for (const n of ["far", "cloud", "folk", "up", "room", "lens", "fog", "how", "mx", "my", "mz"]) u[n] = gl.getUniformLocation(p, n);
    return { p, u };
  }
  function texture(wrap) {
    const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t);
    for (const [k, v] of [[gl.TEXTURE_WRAP_S, wrap], [gl.TEXTURE_WRAP_T, wrap], [gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    return t;
  }
  function begin() {
    P = make(PUFF_V, PUFF_F); F = make(FOG_V, FOG_F); B = make(BAR_V, BAR_F); L = gl.getExtension("EXT_blend_minmax"); lines = gl.createBuffer();
    buf = gl.createBuffer(); tri = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, tri); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    noise = texture(gl.REPEAT); gl.texImage2D(gl.TEXTURE_2D, 0, gl.LUMINANCE, 256, 256, 0, gl.LUMINANCE, gl.UNSIGNED_BYTE, clouds());
    depth = texture(gl.CLAMP_TO_EDGE); gl.texImage2D(gl.TEXTURE_2D, 0, gl.LUMINANCE, 1, 1, 0, gl.LUMINANCE, gl.UNSIGNED_BYTE, new Uint8Array([255]));
    if (cells) cells.fresh = true;
  }
  function start() {
    cv = document.querySelector("#air");
    if (!/[?&]flat/.test(location.search)) gl = cv.getContext("webgl", { alpha: true, premultipliedAlpha: true, antialias: false, depth: false, preserveDrawingBuffer: true });
    try { if (gl) begin(); } catch (e) { console.log("the air is drawn the plain way: " + e.message); gl = null; cv.replaceWith((cv = cv.cloneNode())); }
    if (!gl) flat = cv.getContext("2d");
    else { cv.addEventListener("webglcontextlost", (e) => e.preventDefault()); cv.addEventListener("webglcontextrestored", () => { begin(); if (last) draw(last); }); }
  }
  // How far one sees at some of the places: `at` which ones (from 0, along the rows from the top left), `d` 0 to 255 for 0 m to no end.
  function far({ cols, rows, at, d }) {
    if (!cells || cells.cols !== cols || cells.rows !== rows) cells = { cols, rows, all: new Uint8Array(cols * rows).fill(255), fresh: true };
    nums(at).forEach((n, i) => { cells.all[(rows - 1 - Math.floor(n / cols)) * cols + (n % cols)] = d[i]; });
    cells.fresh = true;
  }

  function draw(d) {
    if (!d.cam) { last = null; if (cv) cv.hidden = true; return; }
    if (!cv) start();
    last = d; cv.hidden = false;
    const wide = innerWidth / innerHeight, w = Math.max(1, Math.round(innerWidth / 2)), h = Math.max(1, Math.round(innerHeight / 2));
    if (size[0] !== w || size[1] !== h || cv.width !== w) { cv.width = w; cv.height = h; size = [w, h]; }
    cv.style.filter = d.look || "";
    const { A, all } = puffs(d, wide);
    if (!gl) return plain(d, A, all, w, h, wide);
    if (gl.isContextLost()) return;
    gl.viewport(0, 0, w, h); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
    gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, noise);
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, depth);
    if (cells?.fresh) { cells.fresh = false; gl.texImage2D(gl.TEXTURE_2D, 0, gl.LUMINANCE, cells.cols, cells.rows, 0, gl.LUMINANCE, gl.UNSIGNED_BYTE, cells.all); }
    const folk = new Float32Array(PEOPLE * 4), some = nums(d.people);
    for (let i = 0; i < PEOPLE && i * 3 + 2 < some.length; i++) folk.set([...into(A, d.cam, some[i * 3], some[i * 3 + 1], some[i * 3 + 2]), 1], i * 4);
    const common = ({ p, u }) => { gl.useProgram(p); gl.uniform1i(u.far, 0); gl.uniform1i(u.cloud, 1); gl.uniform4fv(u.folk, folk); gl.uniform3f(u.up, A.r[2], A.u[2], A.a[2]); gl.uniform2f(u.room, w, h); gl.uniform2f(u.lens, A.half * wide, A.half); };
    for (let i = 0; i < 8; i++) gl.disableVertexAttribArray(i);
    const f = d.fog;
    if (f) {
      common(F);
      const rgb = nums(f.rgb).map((v) => v * (0.25 + 0.75 * (d.day ?? 1)));
      gl.uniform4f(F.u.fog, rgb[0], rgb[1], rgb[2], f.much); gl.uniform4f(F.u.how, f.start, f.reach, 0, d.t + (d.idle || 0));
      [["mx", 0], ["my", 1], ["mz", 2]].forEach(([n, i]) => gl.uniform3f(F.u[n], A.r[i], A.u[i], A.a[i])); // back into the world, so that it stays while the camera turns
      gl.bindBuffer(gl.ARRAY_BUFFER, tri); const l = gl.getAttribLocation(F.p, "at"); gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, 2, gl.FLOAT, false, 0, 0);
      gl.drawArrays(gl.TRIANGLES, 0, 3); gl.disableVertexAttribArray(l);
    }
    const T = tubes(d, A, h);
    if (T.length) {
      const N = 16, v = new Float32Array(T.length * 6 * N); let n = 0;
      for (const t of T) {
        const dx = t.b[0] - t.a[0], dy = t.b[1] - t.a[1], l = Math.hypot(dx, dy) || 1, x = l > 1e-6 && Math.hypot(dx, dy) > 1e-6 ? dx / l : 1, y = Math.hypot(dx, dy) > 1e-6 ? dy / l : 0;
        const at = (end, u, s) => { const p = end ? t.b : t.a, g = Math.max(t.w[1], t.w[3]); return [p[0] + (x * u - y * s) * g, p[1] + (y * u + x * s) * g]; };
        const q = [at(0, -1, -1), at(1, 1, -1), at(1, 1, 1), at(0, -1, 1)];
        for (const i of [0, 1, 2, 0, 2, 3]) { v.set([...q[i], ...t.a, ...t.b, ...t.w, ...t.z, ...t.c], n); n += N; }
      }
      common(B); if (L) gl.blendEquation(L.MAX_EXT); // the pieces of a ring lie over each other
      gl.bindBuffer(gl.ARRAY_BUFFER, lines); gl.bufferData(gl.ARRAY_BUFFER, v, gl.DYNAMIC_DRAW);
      let off = 0; const on = [];
      for (const [name, k] of [["p", 2], ["ab", 4], ["size", 4], ["deep", 2], ["rgba", 4]]) { const l = gl.getAttribLocation(B.p, name); if (l >= 0) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, k, gl.FLOAT, false, N * 4, off * 4); on.push(l); } off += k; }
      gl.drawArrays(gl.TRIANGLES, 0, T.length * 6); gl.blendEquation(gl.FUNC_ADD); for (const l of on) gl.disableVertexAttribArray(l);
    }
    if (!all.length) return;
    if (data.length < all.length * 6 * PARTS) data = new Float32Array(all.length * 6 * PARTS);
    let n = 0;
    for (const p of all) for (const [u, v] of [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]) {
      data[n++] = p.x + u * p.size; data[n++] = p.y + v * p.size; data[n++] = p.z; data[n++] = u; data[n++] = v; data[n++] = p.turn; data[n++] = p.seed; data[n++] = p.size;
      data[n++] = p.rgb[0]; data[n++] = p.rgb[1]; data[n++] = p.rgb[2]; data[n++] = p.a; data[n++] = p.plain;
    }
    common(P);
    gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferData(gl.ARRAY_BUFFER, data.subarray(0, n), gl.DYNAMIC_DRAW);
    let off = 0;
    for (const [name, k] of [["at", 3], ["uv", 2], ["noise", 3], ["rgba", 4], ["plain", 1]]) { const l = gl.getAttribLocation(P.p, name); if (l >= 0) { gl.enableVertexAttribArray(l); gl.vertexAttribPointer(l, k, gl.FLOAT, false, PARTS * 4, off * 4); } off += k; }
    gl.drawArrays(gl.TRIANGLES, 0, all.length * 6);
  }

  // Where the page has no graphics card: soft discs, each behind what is in front of its middle.
  function plain(d, A, all, w, h, wide) {
    flat.clearRect(0, 0, w, h);
    const sees = (u, v) => { if (!cells) return 1e4; const e = Math.min(254, cells.all[(cells.rows - 1 - Math.min(cells.rows - 1, Math.max(0, Math.floor(v * cells.rows)))) * cells.cols + Math.min(cells.cols - 1, Math.max(0, Math.floor(u * cells.cols)))]) / 255; return (10 * e) / (1 - e); };
    if (d.fog) { flat.fillStyle = `rgba(${nums(d.fog.rgb).map((v) => Math.round(v * 255))},${d.fog.much * 0.5})`; flat.fillRect(0, 0, w, h); }
    flat.lineCap = "round";
    for (const t of tubes(d, A, h)) {
      const X = (p) => ((p[0] / wide + 1) / 2) * w, Y = (p) => ((1 - p[1]) / 2) * h, u = (X(t.a) + X(t.b)) / 2 / w, v = (Y(t.a) + Y(t.b)) / 2 / h;
      if (sees(u, v) < (t.z[0] + t.z[1]) / 2 * 0.95 - 0.7) continue;
      const c = t.c.slice(0, 3).map((x) => Math.round(x * 255));
      for (const [k, s, a] of [[t.w[1] * 0.8, c, 0.1], [t.w[1] * 0.35, c, 0.22], [t.w[0] * 2, c.map((x) => Math.round(255 - (255 - x) * 0.3)), 1]]) { flat.strokeStyle = `rgba(${s},${a * t.c[3]})`; flat.lineWidth = Math.max(1, (k * h) / 2); flat.beginPath(); flat.moveTo(X(t.a), Y(t.a)); flat.lineTo(X(t.b) + 0.01, Y(t.b)); flat.stroke(); }
    }
    for (const p of all) {
      const u = 0.5 + p.x / (p.z * A.half * wide) / 2, v = 0.5 - p.y / (p.z * A.half) / 2, r = (p.size / (p.z * A.half) / 2) * h, a = p.a * smooth(-p.size * 0.3, p.size * 0.7, sees(u, v) - p.z);
      if (a < 0.005 || !(r > 0.5)) continue;
      const c = p.rgb.map((x) => Math.round(x * 255)), g = flat.createRadialGradient(u * w, v * h, 0, u * w, v * h, r);
      g.addColorStop(0, `rgba(${c},${a * 0.8})`); g.addColorStop(0.5, `rgba(${c},${a * 0.4})`); g.addColorStop(1, `rgba(${c},0)`);
      flat.fillStyle = g; flat.fillRect(u * w - r, v * h - r, r * 2, r * 2);
    }
  }
  addEventListener("resize", () => { if (last) draw(last); });
  addEventListener("message", ({ data: d }) => { if (d?.action === "air") draw(d); else if (d?.action === "airfar") far(d); });
  return { puffs, axes, into };
})();
