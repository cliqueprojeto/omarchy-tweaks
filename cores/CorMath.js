.pragma library
// Omarchy Tweaks — matemática de cores do Estúdio de cores. Bruno Albertini, MIT.
// Cores internas: {r, g, b} em 0..255 e a (0..1). Matiz em graus.

function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
function byte(n) { return clamp(Math.round(n), 0, 255).toString(16).padStart(2, "0") }

function parse(text) {
  var s = String(text || "").trim().toLowerCase()
  var m = s.match(/^#?([0-9a-f]{3,8})$/)
  if (m) {
    var h = m[1]
    if (h.length === 3 || h.length === 4) h = h.split("").map(function(c) { return c + c }).join("")
    if (h.length !== 6 && h.length !== 8) return null
    return { r: parseInt(h.slice(0, 2), 16), g: parseInt(h.slice(2, 4), 16), b: parseInt(h.slice(4, 6), 16),
             a: h.length === 8 ? parseInt(h.slice(6, 8), 16) / 255 : 1 }
  }
  m = s.match(/^rgba?\(\s*([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:[,\s/]+([\d.]+%?))?\s*\)$/)
  if (m) {
    var a = m[4] === undefined ? 1 : (m[4].endsWith("%") ? parseFloat(m[4]) / 100 : parseFloat(m[4]))
    return { r: clamp(+m[1], 0, 255), g: clamp(+m[2], 0, 255), b: clamp(+m[3], 0, 255), a: clamp(a, 0, 1) }
  }
  m = s.match(/^hsla?\(\s*([\d.]+)(?:deg)?[,\s]+([\d.]+)%[,\s]+([\d.]+)%(?:[,\s/]+([\d.]+))?\s*\)$/)
  if (m) {
    var c = fromHsl(+m[1], +m[2] / 100, +m[3] / 100)
    c.a = m[4] === undefined ? 1 : clamp(+m[4], 0, 1)
    return c
  }
  return null
}

function hex(c, withAlpha) {
  var out = "#" + byte(c.r) + byte(c.g) + byte(c.b)
  return withAlpha && c.a < 0.999 ? out + byte(c.a * 255) : out
}

function toHsv(c) {
  var r = c.r / 255, g = c.g / 255, b = c.b / 255
  var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min, h = 0
  if (d > 0) {
    if (max === r) h = ((g - b) / d + (g < b ? 6 : 0))
    else if (max === g) h = (b - r) / d + 2
    else h = (r - g) / d + 4
    h *= 60
  }
  return { h: h, s: max === 0 ? 0 : d / max, v: max }
}

function fromHsv(h, s, v, a) {
  h = ((h % 360) + 360) % 360
  var f = function(n) { var k = (n + h / 60) % 6; return v - v * s * Math.max(0, Math.min(k, 4 - k, 1)) }
  return { r: f(5) * 255, g: f(3) * 255, b: f(1) * 255, a: a === undefined ? 1 : a }
}

function toHsl(c) {
  var r = c.r / 255, g = c.g / 255, b = c.b / 255
  var max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2, d = max - min, h = toHsv(c).h
  return { h: h, s: d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1)), l: l }
}

function fromHsl(h, s, l, a) {
  h = ((h % 360) + 360) % 360
  var k = function(n) { return (n + h / 30) % 12 }
  var q = s * Math.min(l, 1 - l)
  var f = function(n) { return l - q * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1)) }
  return { r: f(0) * 255, g: f(8) * 255, b: f(4) * 255, a: a === undefined ? 1 : a }
}

function lin(u) { u /= 255; return u <= 0.04045 ? u / 12.92 : Math.pow((u + 0.055) / 1.055, 2.4) }
function unlin(u) { return 255 * (u <= 0.0031308 ? 12.92 * u : 1.055 * Math.pow(u, 1 / 2.4) - 0.055) }

function toOklch(c) {
  var r = lin(c.r), g = lin(c.g), b = lin(c.b)
  var l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  var m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  var s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  var L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
  var A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
  var B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
  var C = Math.sqrt(A * A + B * B), H = Math.atan2(B, A) * 180 / Math.PI
  return { l: L, c: C, h: (H + 360) % 360 }
}

function fromOklch(L, C, H, a) {
  var hr = H * Math.PI / 180, A = C * Math.cos(hr), B = C * Math.sin(hr)
  var l = Math.pow(L + 0.3963377774 * A + 0.2158037573 * B, 3)
  var m = Math.pow(L - 0.1055613458 * A - 0.0638541728 * B, 3)
  var s = Math.pow(L - 0.0894841775 * A - 1.2914855480 * B, 3)
  return {
    r: clamp(unlin(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), 0, 255),
    g: clamp(unlin(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s), 0, 255),
    b: clamp(unlin(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s), 0, 255),
    a: a === undefined ? 1 : a
  }
}

function round(n, d) { var p = Math.pow(10, d || 0); return Math.round(n * p) / p }
function alphaText(a) { return String(round(a, 2)) }

function formats(c) {
  var hsl = toHsl(c), hsv = toHsv(c), ok = toOklch(c), R = Math.round(c.r), G = Math.round(c.g), B = Math.round(c.b)
  var A = c.a < 0.999
  return [
    { key: "HEX", value: hex(c, true) },
    { key: "RGB", value: A ? "rgba(" + R + ", " + G + ", " + B + ", " + alphaText(c.a) + ")" : "rgb(" + R + ", " + G + ", " + B + ")" },
    { key: "HSL", value: "hsl(" + Math.round(hsl.h) + ", " + Math.round(hsl.s * 100) + "%, " + Math.round(hsl.l * 100) + "%" + (A ? " / " + alphaText(c.a) : "") + ")" },
    { key: "HSV", value: "hsv(" + Math.round(hsv.h) + ", " + Math.round(hsv.s * 100) + "%, " + Math.round(hsv.v * 100) + "%)" },
    { key: "OKLCH", value: "oklch(" + round(ok.l, 3) + " " + round(ok.c, 3) + " " + round(ok.h, 1) + (A ? " / " + alphaText(c.a) : "") + ")" },
    { key: "QML", value: "Qt.rgba(" + round(c.r / 255, 3) + ", " + round(c.g / 255, 3) + ", " + round(c.b / 255, 3) + ", " + alphaText(c.a) + ")" }
  ]
}

function luminance(c) { return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b) }
function contrast(c1, c2) {
  var a = luminance(c1), b = luminance(c2)
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
}
function grade(ratio) { return ratio >= 7 ? "AAA" : ratio >= 4.5 ? "AA" : ratio >= 3 ? "AA+" : "—" }

// Harmonias em OKLCH: mantêm a luminosidade percebida e só giram o matiz,
// o que dá paletas mais equilibradas que o giro em HSL.
function harmony(c, kind) {
  var o = toOklch(c), out = []
  var rot = function(deg, dl, dc) {
    return fromOklch(clamp(o.l + (dl || 0), 0.08, 0.98), Math.max(0, o.c * (dc === undefined ? 1 : dc)), (o.h + deg + 360) % 360, 1)
  }
  switch (kind) {
    case "complementar": out = [rot(0, -0.18), rot(0), rot(0, 0.16, 0.6), rot(180), rot(180, -0.15)]; break
    case "analogas": out = [rot(-40), rot(-20), rot(0), rot(20), rot(40)]; break
    case "triade": out = [rot(0), rot(120), rot(240), rot(0, 0.2, 0.4), rot(0, -0.2)]; break
    case "tetrade": out = [rot(0), rot(90), rot(180), rot(270), rot(0, 0.22, 0.3)]; break
    case "dividida": out = [rot(0), rot(150), rot(210), rot(0, 0.18, 0.5), rot(0, -0.18)]; break
    case "monocromatica": out = [-0.3, -0.15, 0, 0.12, 0.24].map(function(dl) { return rot(0, dl, dl > 0 ? 1 - dl : 1) }); break
    case "interface":
      // Fundo, superfície, texto, destaque e realce para um tema.
      out = [fromOklch(0.2, Math.min(o.c, 0.03), o.h, 1), fromOklch(0.28, Math.min(o.c, 0.04), o.h, 1),
             fromOklch(0.93, Math.min(o.c, 0.02), o.h, 1), rot(0), fromOklch(clamp(o.l, 0.55, 0.85), o.c, (o.h + 180) % 360, 1)]
      break
    default: out = [-0.32, -0.16, 0, 0.14, 0.28].map(function(dl) { return rot(0, dl, 0.9) })
  }
  return out.map(function(x) { return hex(x, false) })
}
