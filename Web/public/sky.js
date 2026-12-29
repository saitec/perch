// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The sky, as a shader. It drifts all the time, and while the Mac works,
//  small signs stream up through it. Bloom.swift draws the same on the iPhone.
//  Without WebGL the gradient in style.css stays.

const SIGNS = ' .:-=+*^'
const SHADER = `
precision highp float;
uniform vec2 size; uniform float time, scale, work, heat; uniform sampler2D signs;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.), f.x), f.y);
}
float cloud(vec2 p) { return noise(p) * .55 + noise(p * 2.1 + 7.) * .3 + noise(p * 4.3 + 3.) * .15; }
vec3 ramp(float at, vec3 a, vec3 b, vec3 c, vec3 d) { return at < .45 ? mix(a, b, at / .45) : at < .75 ? mix(b, c, (at - .45) / .3) : mix(c, d, (at - .75) / .25); }
void main() {
  vec2 spot = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y), at = spot / size, even = spot / max(size.x, size.y);
  float t = time * .05;
  // Slow currents bend everything else.
  vec2 bend = vec2(cloud(even * 2.2 + vec2(t, -t * .6)), cloud(even * 2.2 + vec2(5. - t * .7, t))) - .5;
  float down = clamp(at.y + bend.y * .75 + (at.x - .5) * .12, 0., 1.), glow = smoothstep(.75, .0, distance(at + bend * .7, vec2(.95, .08)));
  vec3 day = mix(ramp(down, vec3(.10, .35, .87), vec3(.17, .52, .95), vec3(.19, .61, .97), vec3(.36, .80, 1.)), vec3(.42, .42, .98), glow * .85);
  vec3 dusk = mix(ramp(down, vec3(.40, .32, .90), vec3(.86, .36, .58), vec3(.95, .50, .46), vec3(1., .69, .50)), vec3(1., .58, .46), glow * .7);
  vec3 ink = mix(day, dusk, heat);
  // Silk: broad soft folds, lit from one side.
  float fold = sin((even.x * 1.5 - even.y * .9 + bend.x * 1.5 + bend.y) * 6. + t * 3.);
  ink += (smoothstep(-.2, 1., fold) * .13 - smoothstep(.2, 1., -fold) * .06) * (1. - heat * .4);
  float white = smoothstep(.42, .9, cloud(vec2(even.x * 3.4 + t * .8, even.y * 5. - 2.)) + smoothstep(.72, 1.08, at.y) * .75 - .28);
  ink = mix(ink, vec3(1.), white * smoothstep(.70, 1., at.y) * (.85 - heat * .5));
  if (work > .01) {
    vec2 box = vec2(14., 20.) * scale, cell = floor(spot / box), in_ = fract(spot / box);
    float a = sin(cell.x * .35 + sin(cell.y * .21 - time * .9) * 1.6), b = sin(cell.y * .28 + time * 1.4 + cos(cell.x * .23 + time * .4) * 1.7);
    float much = pow(clamp((a + b) * .25 + .5, 0., 1.), 1.5);
    float sign = texture2D(signs, vec2((floor(much * 7.99) + in_.x) / 8., in_.y)).a;
    // Quieter in the middle, where the words are.
    float room = smoothstep(.10, .62, distance(at, vec2(.5, .52)));
    ink = mix(ink, vec3(1.), sign * work * (.12 + .5 * much) * (.28 + .72 * room));
  }
  gl_FragColor = vec4(ink, 1.);
}`

/** Fills the window, or `box` when it lives in one. */
export function sky(canvas, mood, box) {
  const gl = canvas.getContext('webgl', { alpha: false, antialias: false, powerPreference: 'low-power' })
  if (!gl) return canvas.remove()
  const program = gl.createProgram()
  for (const [kind, words] of [[gl.VERTEX_SHADER, 'attribute vec2 at; void main() { gl_Position = vec4(at, 0, 1); }'], [gl.FRAGMENT_SHADER, SHADER]]) {
    const one = gl.createShader(kind)
    gl.shaderSource(one, words)
    gl.compileShader(one)
    gl.attachShader(program, one)
  }
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return canvas.remove()
  gl.useProgram(program)
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW)
  gl.enableVertexAttribArray(0)
  gl.vertexAttribPointer(gl.getAttribLocation(program, 'at'), 2, gl.FLOAT, false, 0, 0)

  // All signs side by side in one small picture.
  const sheet = document.createElement('canvas'), pen = sheet.getContext('2d')
  ;  [sheet.width, sheet.height] = [512, 64]
  pen.font = '600 50px ui-monospace, Menlo, monospace'; pen.textAlign = 'center'; pen.textBaseline = 'middle'; pen.fillStyle = '#fff'
  ;[...SIGNS].forEach((one, at) => pen.fillText(one, at * 64 + 32, 34))
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture())
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, sheet)
  gl.generateMipmap(gl.TEXTURE_2D)
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)

  const place = Object.fromEntries(['size', 'time', 'scale', 'work', 'heat'].map(name => [name, gl.getUniformLocation(program, name)]))
  const still = matchMedia('(prefers-reduced-motion: reduce)')
  let work = 0, heat = 0, before = 0, drawn = '', seen = 0, slow = 0, fine = 1
  canvas.addEventListener('webglcontextlost', () => canvas.remove())
  function frame(now) {
    if (!canvas.isConnected) return
    requestAnimationFrame(frame)
    // Where drawing is slow it gets softer, which nobody sees on a sky, and then calmer. A press comes first.
    slow = now - seen > 60 ? slow + 1 : Math.max(slow - 1, 0)
    seen = now
    if (slow > 4 && fine > .3) [fine, slow] = [fine * .6, 0]
    // Thirty a second is plenty for a sky.
    if (now - before < (slow > 4 ? 400 : 32)) return
    const { works, asks, rests } = mood()
    if (rests && now - before < 400) return
    const step = still.matches ? 1 : Math.min((now - before) / 700, 1)
    before = now
    work += ((works ? 1 : 0) - work) * step
    heat += ((asks ? 1 : 0) - heat) * step
    const scale = Math.min(devicePixelRatio, 2) * fine, width = Math.round((box?.clientWidth ?? innerWidth) * scale), height = Math.round((box?.clientHeight ?? innerHeight) * scale)
    if (still.matches) { const same = [works, asks, width, height].join(); if (same === drawn) return; drawn = same }
    if (canvas.width !== width || canvas.height !== height) { [canvas.width, canvas.height] = [width, height]; gl.viewport(0, 0, width, height) }
    gl.uniform2f(place.size, width, height)
    gl.uniform1f(place.time, still.matches ? 8 : now / 1000)
    gl.uniform1f(place.scale, scale)
    gl.uniform1f(place.work, work)
    gl.uniform1f(place.heat, heat)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }
  requestAnimationFrame(frame)
}
