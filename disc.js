// The app's voice recorder as a picture you can turn, see lib/features/capture/voice_disc.dart.
// Each digit is how loud a quarter of a second was in a real recording.
const loud = '77999999996666899999995444898798879695279978722212188456677445454520544432513424241220000005554453342311'
const canvas = document.getElementById('disc'), g = canvas.getContext('2d')
const cell = .25, cells = 48.5, turn = cell * cells, end = loud.length * cell, whole = 2 * Math.PI
const inward = whole / cells * Math.sqrt(3) / 2, still = matchMedia('(prefers-reduced-motion: reduce)'), night = matchMedia('(prefers-color-scheme: dark)')
// it opens at the end of the note and winds itself back, which also shows that it turns
let at = still.matches ? 15 : end, speed = still.matches ? 0 : -21, from = null, last = 0, moved = 0, waiting = false

const clock = s => Math.floor(s / 60) + ':' + String(Math.floor(s % 60)).padStart(2, '0')

function hexagon(turned, far, wide, color) {
  const x = Math.sin(turned) * far, y = -Math.cos(turned) * far
  g.fillStyle = color
  g.beginPath()
  for (let i = 0; i < 6; i++) {
    const a = turned + i * whole / 6, r = wide / Math.sqrt(3)
    g.lineTo(x + Math.sin(a) * r, y - Math.cos(a) * r)
  }
  g.fill()
}

function draw() {
  const size = canvas.clientWidth, dots = devicePixelRatio, dark = night.matches
  if (canvas.width != Math.round(size * dots)) canvas.width = canvas.height = Math.round(size * dots)
  const outer = size / 2 - 22, edge = outer * .93, hub = edge * .36, line = dark ? '245,165,36' : '28,28,30'
  g.setTransform(dots, 0, 0, dots, size / 2 * dots, (size / 2 + 6) * dots)
  g.clearRect(-size, -size, 2 * size, 2 * size)
  g.fillStyle = dark ? '#2a2a2d' : '#fff'
  g.beginPath()
  g.arc(0, 0, outer, 0, whole)
  g.fill()
  g.strokeStyle = `rgba(${line},.35)`
  g.lineWidth = 1.5
  for (let i = 0; i < 72; i++) {
    const a = at / turn * whole + i * whole / 72, x = Math.sin(a), y = -Math.cos(a)
    g.beginPath()
    g.moveTo(x * (outer - (i % 6 ? 6 : 9)), y * (outer - (i % 6 ? 6 : 9)))
    g.lineTo(x * (outer - 3), y * (outer - 3))
    g.stroke()
  }
  const first = Math.floor(at / cell), behind = Math.floor(Math.log(edge / hub) / inward * cells)
  for (let k = first - behind; k <= first + cells * .42; k++) {
    // how many turns ago this cell passed the needle, below zero when it is still to come
    const ago = (at - (k + .5) * cell) / turn, far = edge * Math.exp(-ago * inward), room = whole * far / cells, turned = ago * whole
    g.globalAlpha = Math.max(0, Math.min(1, ago < 0 ? 1 + ago / .42 : (far - hub) / 24))
    hexagon(turned, far, room * .93, `rgba(${line},.07)`)
    if (loud[k]) hexagon(turned, far, room * (.26 + .07 * loud[k]), ago > 0 ? '#f5a524' : `rgba(${line},.28)`)
  }
  g.globalAlpha = 1
  g.strokeStyle = g.fillStyle = dark ? '#f5a524' : '#1c1c1e'
  g.lineCap = 'round'
  for (const [wide, a, b] of [[2.5, outer + 4, edge - 14], [10, outer + 10, outer]]) {
    g.lineWidth = wide
    g.beginPath()
    g.moveTo(0, -a)
    g.lineTo(0, -b)
    g.stroke()
  }
  g.textAlign = 'center'
  g.font = `700 ${size * .085}px Atkinson, sans-serif`
  g.fillText(clock(at), 0, size * .018)
  g.font = `${Math.max(14, size * .032)}px Atkinson, sans-serif`
  g.fillText('of ' + clock(end), 0, size * .066)
  canvas.setAttribute('aria-valuenow', Math.round(at))
  canvas.setAttribute('aria-valuetext', `${clock(at)} of ${clock(end)}`)
}

function to(s) {
  at = Math.max(0, Math.min(end, s))
  if (at != s) speed = 0
  if (!waiting) requestAnimationFrame(frame)
  waiting = true
}

function frame(now) {
  waiting = false
  const passed = Math.min(.04, (now - last) / 1000)
  last = now
  // a turn that is let go slows down like the one in the app
  if (from === null && Math.abs(speed) > .8) {
    speed *= Math.exp(-passed * 1.9)
    to(at + speed * passed)
  }
  draw()
}

const angle = e => {
  const box = canvas.getBoundingClientRect()
  return Math.atan2(e.clientY - box.top - box.height / 2, e.clientX - box.left - box.width / 2)
}
canvas.addEventListener('pointerdown', e => {
  canvas.setPointerCapture(e.pointerId)
  from = angle(e)
  speed = 0
  moved = e.timeStamp
})
canvas.addEventListener('pointermove', e => {
  if (from === null) return
  const now = angle(e), by = ((now - from + 3 * Math.PI) % whole - Math.PI) / whole * turn, passed = Math.max(1, e.timeStamp - moved) / 1000
  from = now
  moved = e.timeStamp
  speed += (by / passed - speed) * .4
  to(at + by)
})
const drop = e => {
  if (from === null) return
  from = null
  // a hand that rested before it let go throws nothing
  if (still.matches || e.timeStamp - moved > 60) speed = 0
  speed = Math.max(-60, Math.min(60, speed))
  to(at)
}
canvas.addEventListener('pointerup', drop)
canvas.addEventListener('pointercancel', drop)
canvas.addEventListener('keydown', e => {
  const by = {ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1, Home: -end, End: end}[e.key]
  if (!by) return
  e.preventDefault()
  speed = 0
  to(at + by)
})
new ResizeObserver(() => to(at)).observe(canvas)
night.addEventListener('change', () => to(at))
document.fonts.load('700 40px Atkinson').then(() => to(at))
