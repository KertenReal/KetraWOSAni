#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# KetraWOS 1 — Tüm 3 Videoyu Üreten Birleşik HyperFrames Betiği (240x240, 60fps)
# Çıktılar:
#   1) ketrawos-logo-morph-240x240.mp4     ( 8.25s — Kristal <-> Saat Döngüsü)
#   2) ketrawos-dualboot-ketra-240x240.mp4 ( 9.15s — Dual Boot + Kristal -> 1. Animasyon)
#   3) ketrawos-dualboot-tcl-240x240.mp4   ( 1.70s — Dual Boot: Kısa TCL)
# ==============================================================================

WORKDIR="$(pwd)/ketrawos-workspace"
MORPH_DIR="$WORKDIR/projects/ketrawos-logo-morph"
KETRA_DIR="$WORKDIR/projects/ketrawos-dualboot-ketra"
TCL_DIR="$WORKDIR/projects/ketrawos-dualboot-tcl"
OUT_DIR="$WORKDIR/output"
HF_BIN="$WORKDIR/node_modules/.bin/hyperframes"

log()  { printf "\n\033[1;36m[KetraWOS]\033[0m %s\n" "$1"; }
ok()   { printf "\033[1;32m[OK]\033[0m %s\n" "$1"; }
fail() { printf "\033[1;31m[HATA]\033[0m %s\n" "$1" >&2; exit 1; }

# 1. Ön Gereksinim Kontrolü
log "1/6 — Sistem gereksinimleri kontrol ediliyor..."
command -v node    >/dev/null 2>&1 || fail "Node.js bulunamadı (22+ gerekli)."
command -v npm     >/dev/null 2>&1 || fail "npm bulunamadı."
command -v ffmpeg  >/dev/null 2>&1 || fail "FFmpeg bulunamadı."
command -v ffprobe >/dev/null 2>&1 || fail "ffprobe bulunamadı."

NODE_MAJOR="$(node -p "process.versions.node.split('.')[0]")"
if [ "$NODE_MAJOR" -lt 22 ]; then
  fail "Node.js 22+ gerekli (mevcut: v$(node -v))."
fi
ok "Node.js $(node -v), FFmpeg ve FFprobe hazır."

# 2. HyperFrames Kurulumu
log "2/6 — HyperFrames kuruluyor ($WORKDIR)..."
mkdir -p "$WORKDIR" "$MORPH_DIR/assets/fonts" "$KETRA_DIR/assets/fonts" "$TCL_DIR/assets/fonts" "$OUT_DIR"
cd "$WORKDIR"

if [ ! -f "$WORKDIR/package.json" ]; then
  npm init -y >/dev/null
fi

npm install --no-fund hyperframes
[ -x "$HF_BIN" ] || fail "HyperFrames kurulamadı: $HF_BIN"
ok "HyperFrames kuruldu."

# 3. Güvenlik, Ortam ve Lexend Font Doğrulaması
log "3/6 — Güvenlik, ortam ve Lexend font doğrulaması yapılıyor..."
npm audit --audit-level=critical
ok "npm audit (critical) temiz."

"$HF_BIN" browser ensure
DOCTOR_JSON="$("$HF_BIN" doctor --json)"
node -e '
  const data = JSON.parse(process.argv[1]);
  const checks = Array.isArray(data.checks) ? data.checks : [];
  for (const c of checks) {
    console.log((c.ok ? "[PASS] " : "[INFO] ") + c.name + ": " + (c.detail || ""));
  }
  for (const req of ["ffmpeg", "ffprobe", "chrome"]) {
    const found = checks.find((c) => String(c.name || "").toLowerCase().includes(req));
    if (!found || !found.ok) {
      console.error("Gerekli bileşen hazır değil:", req, found || "bulunamadı");
      process.exit(1);
    }
  }
' "$DOCTOR_JSON"
ok "FFmpeg, FFprobe ve sandboxed Chrome doğrulandı."

node -e '
  const fs = require("fs");
  const path = require("path");
  const { createHash } = require("crypto");
  const targets = process.argv.slice(1);

  (async () => {
    const gsapUrl = "https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js";
    const gRes = await fetch(gsapUrl);
    if (!gRes.ok) throw new Error("GSAP HTTP " + gRes.status);
    const gBody = await gRes.text();
    if (!gBody.includes("GSAP") && !gBody.includes("GreenSock")) {
      throw new Error("Beklenmeyen GSAP içeriği");
    }
    console.log("GSAP SHA-256: " + createHash("sha256").update(gBody).digest("hex"));

    const cssUrl = "https://fonts.googleapis.com/css2?family=Lexend:wght@700&display=swap";
    const cRes = await fetch(cssUrl, {
      headers: {
        "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36"
      }
    });
    if (!cRes.ok) throw new Error("Lexend CSS HTTP " + cRes.status);
    const cssText = await cRes.text();
    const matches = [...cssText.matchAll(/url\((https:\/\/fonts\.gstatic\.com\/[^)]+\.woff2)\)/g)];
    if (!matches.length) throw new Error("Lexend woff2 adresi bulunamadı");
    const fontUrl = matches[matches.length - 1][1];

    const fRes = await fetch(fontUrl);
    if (!fRes.ok) throw new Error("Lexend WOFF2 HTTP " + fRes.status);
    const buf = Buffer.from(await fRes.arrayBuffer());
    if (buf.subarray(0, 4).toString("ascii") !== "wOF2") {
      throw new Error("Geçersiz WOFF2 font başlığı");
    }
    for (const out of targets) {
      fs.mkdirSync(path.dirname(out), { recursive: true });
      fs.writeFileSync(out, buf);
    }
    console.log("Lexend 700 woff2 doğrulandı (" + buf.length + " bayt).");
  })().catch((err) => {
    console.error("Varlık doğrulama hatası:", err.message);
    process.exit(1);
  });
' "$MORPH_DIR/assets/fonts/lexend.woff2" "$KETRA_DIR/assets/fonts/lexend.woff2" "$TCL_DIR/assets/fonts/lexend.woff2"
ok "GSAP ve Lexend fontu güvenle doğrulandı."

# 4. Tüm 3 Kompozisyon Dosyasını Oluşturma
log "4/6 — 3 video projesi oluşturuluyor..."

# --- PROJE 1: Logo Dönüşüm Döngüsü (8.25s) ---
cat <<'EOF' > "$MORPH_DIR/index.html"
<!doctype html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=240, height=240" />
  <title>KetraWOS 1 — Logo Morph Loop 8.25s (240x240)</title>
  <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
  <style>
    @font-face {
      font-family: "Lexend";
      src: url("assets/fonts/lexend.woff2") format("woff2");
      font-weight: 700;
      font-style: normal;
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; width: 240px; height: 240px; overflow: hidden; background: #000000; }
    #root { position: relative; width: 100%; height: 100%; overflow: hidden; background: #000000; font-family: "Lexend", sans-serif; }
    .clip { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; }
    #morph-stage { position: relative; width: 240px; height: 240px; perspective: 100px; perspective-origin: 50% 47.5%; }
    #brand-row {
      position: absolute; left: 50%; top: 0; width: 73.92px; height: 15.12px;
      margin-left: -36.96px; margin-top: -7.56px;
      display: flex; align-items: center; justify-content: center; gap: 4.2px;
      pointer-events: none; transform-origin: 50% 50%; backface-visibility: visible;
      white-space: nowrap; opacity: 0; z-index: 1;
    }
    #logo-wrap { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; z-index: 2; }
    #logo-svg { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #ketra-word { display: inline-block; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 10.92px; line-height: 1; letter-spacing: -0.01em; color: #ffffff; }
    #ver-badge { display: inline-block; width: 8.4px; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 10.92px; line-height: 1; text-align: center; color: #ffffff; }
  </style>
</head>
<body>
  <div id="root" data-composition-id="ketrawos-logo-morph" data-start="0" data-duration="8.25" data-width="240" data-height="240">
    <section id="morph-clip" class="clip" data-start="0" data-duration="8.25" data-track-index="1">
      <div id="morph-stage">
        <div id="brand-row">
          <span id="ketra-word">KetraWOS</span>
          <span id="ver-badge">1</span>
        </div>

        <div id="logo-wrap">
          <svg id="logo-svg" viewBox="0 0 240 240" width="240" height="240">
            <g id="hand-lb-group">
              <path id="lb-dark" d="M 125.8,136.1 L 75.5,165.1 L 45.5,157.0 L 53.5,127.0 L 103.8,98.0 Z" fill="#8A5A00" />
              <path id="lb-light" d="M 117.6,133.8 L 75.2,158.3 L 50.7,154.0 L 59.1,130.7 L 101.6,106.2 Z" fill="#DD9500" />
            </g>
            <g id="hand-rb-group">
              <path id="rb-dark" d="M 136.2,98.0 L 186.4,127.0 L 194.5,157.0 L 164.4,165.1 L 114.2,136.1 Z" fill="#008CAA" />
              <path id="rb-light" d="M 138.4,106.2 L 180.8,130.7 L 189.3,154.0 L 164.8,158.3 L 122.4,133.8 Z" fill="#82E9FF" />
            </g>
            <g id="hand-top-group">
              <path id="top-dark" d="M 98.0,100.0 L 98.0,60.0 L 120.0,38.0 L 142.0,60.0 L 142.0,100.0 Z" fill="#8C0020" />
              <path id="top-light" d="M 104.0,94.0 L 104.0,63.0 L 120.0,44.0 L 136.0,63.0 L 136.0,94.0 Z" fill="#FF0055" />
            </g>
            <circle id="center-dot-outer" cx="120.0" cy="114.0" r="34.6" fill="#950000" />
            <circle id="center-dot-inner" cx="120.0" cy="114.0" r="28.4" fill="#E00000" />
          </svg>
        </div>
      </div>
    </section>
  </div>
  <script>
    const SHAPES = {
      topDarkOrig:  "M 98.0,100.0 L 98.0,60.0 L 120.0,38.0 L 142.0,60.0 L 142.0,100.0 Z",
      topDarkHand:  "M 115.50,102.00 L 115.50,32.50 L 120.00,28.00 L 124.50,32.50 L 124.50,102.00 Z",
      topLightOrig: "M 104.0,94.0 L 104.0,63.0 L 120.0,44.0 L 136.0,63.0 L 136.0,94.0 Z",
      topLightHand: "M 117.05,100.00 L 117.05,33.14 L 120.00,30.19 L 122.95,33.14 L 122.95,100.00 Z",
      lbDarkOrig:   "M 125.8,136.1 L 75.5,165.1 L 45.5,157.0 L 53.5,127.0 L 103.8,98.0 Z",
      lbDarkHand:   "M 111.96,124.07 L 72.73,146.72 L 66.31,145.00 L 68.03,138.58 L 107.26,115.93 Z",
      lbLightOrig:  "M 117.6,133.8 L 75.2,158.3 L 50.7,154.0 L 59.1,130.7 L 101.6,106.2 Z",
      lbLightHand:  "M 109.45,123.73 L 72.51,145.06 L 68.20,143.90 L 69.36,139.60 L 106.30,118.27 Z",
      rbDarkOrig:   "M 136.2,98.0 L 186.4,127.0 L 194.5,157.0 L 164.4,165.1 L 114.2,136.1 Z",
      rbDarkHand:   "M 132.69,116.02 L 182.40,144.72 L 184.09,151.00 L 177.80,152.68 L 128.09,123.98 Z",
      rbLightOrig:  "M 138.4,106.2 L 180.8,130.7 L 189.3,154.0 L 164.8,158.3 L 122.4,133.8 Z",
      rbLightHand:  "M 133.65,118.36 L 181.07,145.74 L 182.19,149.90 L 178.02,151.02 L 130.60,123.64 Z"
    };

    const TEXT_WAYPOINTS = [
      [0.00, 114.0, -38.0, -92.0],
      [0.25, 152.0, -28.0, -56.0],
      [0.50, 178.0, -10.0, -28.0],
      [0.75, 192.0,  +7.0, -10.0],
      [1.00, 195.5, +16.0,   0.0]
    ];

    function evalCatmullRom(u) {
      const clamped = Math.max(0, Math.min(1, u));
      for (let i = 0; i < TEXT_WAYPOINTS.length - 1; i++) {
        const w1 = TEXT_WAYPOINTS[i];
        const w2 = TEXT_WAYPOINTS[i + 1];
        if (clamped <= w2[0] || i === TEXT_WAYPOINTS.length - 2) {
          const span = w2[0] - w1[0];
          const t = span > 0 ? (clamped - w1[0]) / span : 0;
          const w0 = TEXT_WAYPOINTS[Math.max(0, i - 1)];
          const w3 = TEXT_WAYPOINTS[Math.min(TEXT_WAYPOINTS.length - 1, i + 2)];
          const t2 = t * t;
          const t3 = t2 * t;
          const out = [0, 0, 0];
          for (let k = 1; k <= 3; k++) {
            const p0 = w0[k], p1 = w1[k], p2 = w2[k], p3 = w3[k];
            out[k - 1] = 0.5 * (
              (2 * p1) +
              (-p0 + p2) * t +
              (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
              (-p0 + 3 * p1 - 3 * p2 + p3) * t3
            );
          }
          return out;
        }
      }
      return [195.5, 16, 0];
    }

    const brandRow = document.getElementById("brand-row");
    const textAnim = { uIn: 0, uOut: 0 };

    function updateText3D() {
      const u = Math.max(0, Math.min(1, textAnim.uIn - textAnim.uOut));
      const [yc, zc, rx] = evalCatmullRom(u);
      const op = Math.max(0, Math.min(1, (u - 0.10) / 0.16));

      brandRow.style.transform =
        `translate3d(0px, ${yc.toFixed(2)}px, ${zc.toFixed(2)}px) rotateX(${rx.toFixed(2)}deg)`;
      brandRow.style.opacity = op.toFixed(3);
      brandRow.style.zIndex = zc < 0 ? "1" : "3";
    }

    updateText3D();

    const tl = gsap.timeline({ paused: true, onUpdate: updateText3D });

    const MORPH_IN = 2.73;
    tl.fromTo("#top-dark",  { attr: { d: SHAPES.topDarkOrig } },  { attr: { d: SHAPES.topDarkHand },  duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#top-light", { attr: { d: SHAPES.topLightOrig } }, { attr: { d: SHAPES.topLightHand }, duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#lb-dark",   { attr: { d: SHAPES.lbDarkOrig } },   { attr: { d: SHAPES.lbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#lb-light",  { attr: { d: SHAPES.lbLightOrig } },  { attr: { d: SHAPES.lbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#rb-dark",   { attr: { d: SHAPES.rbDarkOrig } },   { attr: { d: SHAPES.rbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#rb-light",  { attr: { d: SHAPES.rbLightOrig } },  { attr: { d: SHAPES.rbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#center-dot-outer", { attr: { r: 34.6 } }, { attr: { r: 19.35 }, duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#center-dot-inner", { attr: { r: 28.4 } }, { attr: { r: 15.75 }, duration: MORPH_IN, ease: "sine.inOut" }, 0);

    tl.fromTo(textAnim, { uIn: 0 }, { uIn: 1, duration: 2.15, ease: "power1.inOut" }, 0.80);

    const SPIN_START = 0.73;
    const T1 = 3.33, T2 = 1.12, T3 = 2.80;
    const K_IN = 3.0;
    const K_OUT = 3.0;
    const DENOM = T1 / K_IN + T2 + T3 / K_OUT;
    const HANDS = [
      { id: "#hand-lb-group",  total:  360 },
      { id: "#hand-rb-group",  total:  720 },
      { id: "#hand-top-group", total: 1440 }
    ];
    for (const h of HANDS) {
      const a1 = h.total * (T1 / K_IN) / DENOM;
      const a2 = a1 + h.total * T2 / DENOM;
      tl.to(h.id, { rotation: a1,      svgOrigin: "120 114", duration: T1, ease: "power2.in" },  SPIN_START);
      tl.to(h.id, { rotation: a2,      svgOrigin: "120 114", duration: T2, ease: "none" },       SPIN_START + T1);
      tl.to(h.id, { rotation: h.total, svgOrigin: "120 114", duration: T3, ease: "power2.out" }, SPIN_START + T1 + T2);
    }

    const revShapeStart = SPIN_START + T1 + T2; // 5.18s
    const MORPH_OUT = 2.90;

    tl.fromTo(textAnim, { uOut: 0 }, { uOut: 1, duration: 2.05, ease: "power1.inOut" }, revShapeStart);

    tl.to("#top-dark",  { attr: { d: SHAPES.topDarkOrig },  duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#top-light", { attr: { d: SHAPES.topLightOrig }, duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#lb-dark",   { attr: { d: SHAPES.lbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#lb-light",  { attr: { d: SHAPES.lbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#rb-dark",   { attr: { d: SHAPES.rbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#rb-light",  { attr: { d: SHAPES.rbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#center-dot-outer", { attr: { r: 34.6 }, duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#center-dot-inner", { attr: { r: 28.4 }, duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to({}, { duration: 0.17 }, revShapeStart + MORPH_OUT);

    window.__timelines = window.__timelines || {};
    window.__timelines["ketrawos-logo-morph"] = tl;
  </script>
</body>
</html>
EOF

# --- PROJE 2: Dual Boot -> Kristal Logo Gelişi + 1. Animasyonun Aynısı (9.15s) ---
cat <<'EOF' > "$KETRA_DIR/index.html"
<!doctype html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=240, height=240" />
  <title>KetraWOS 1 — Dual Boot 9.15s (240x240)</title>
  <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
  <style>
    @font-face {
      font-family: "Lexend";
      src: url("assets/fonts/lexend.woff2") format("woff2");
      font-weight: 700;
      font-style: normal;
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; width: 240px; height: 240px; overflow: hidden; background: #000000; }
    #root { position: relative; width: 100%; height: 100%; overflow: hidden; background: #000000; font-family: "Lexend", sans-serif; }
    .clip { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; }
    #dualboot-stage { position: relative; width: 240px; height: 240px; perspective: 100px; perspective-origin: 50% 47.5%; }
    #brand-row {
      position: absolute; left: 50%; top: 0; width: 73.92px; height: 15.12px;
      margin-left: -36.96px; margin-top: -7.56px;
      display: flex; align-items: center; justify-content: center; gap: 4.2px;
      pointer-events: none; transform-origin: 50% 50%; backface-visibility: visible;
      white-space: nowrap; opacity: 0; z-index: 1;
    }
    #logo-wrap { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; z-index: 2; }
    #logo-svg { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #ketra-menu-row { position: absolute; top: 76px; left: 104px; height: 20px; display: flex; align-items: center; gap: 5px; pointer-events: none; z-index: 4; }
    #ketra-menu-word { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #ketra-menu-ver { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #row-tcl { position: absolute; top: 138px; left: 0; width: 240px; height: 20px; display: flex; align-items: center; justify-content: center; gap: 8px; pointer-events: none; z-index: 4; }
    #tcl-label { width: 82px; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #e5e7eb; white-space: nowrap; }
    #ketra-word { display: inline-block; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 10.92px; line-height: 1; letter-spacing: -0.01em; color: #ffffff; }
    #ver-badge { display: inline-block; width: 8.4px; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 10.92px; line-height: 1; text-align: center; color: #ffffff; }
  </style>
</head>
<body>
  <div id="root" data-composition-id="ketrawos-dualboot-ketra" data-start="0" data-duration="9.15" data-width="240" data-height="240">
    <section id="dualboot-clip" class="clip" data-start="0" data-duration="9.15" data-track-index="1">
      <div id="dualboot-stage">
        <div id="brand-row">
          <span id="ketra-word">KetraWOS</span>
          <span id="ver-badge">1</span>
        </div>

        <div id="logo-wrap">
          <svg id="logo-svg" viewBox="0 0 240 240" width="240" height="240">
            <g id="hand-lb-group">
              <path id="lb-dark" d="M 125.8,136.1 L 75.5,165.1 L 45.5,157.0 L 53.5,127.0 L 103.8,98.0 Z" fill="#8A5A00" />
              <path id="lb-light" d="M 117.6,133.8 L 75.2,158.3 L 50.7,154.0 L 59.1,130.7 L 101.6,106.2 Z" fill="#DD9500" />
            </g>
            <g id="hand-rb-group">
              <path id="rb-dark" d="M 136.2,98.0 L 186.4,127.0 L 194.5,157.0 L 164.4,165.1 L 114.2,136.1 Z" fill="#008CAA" />
              <path id="rb-light" d="M 138.4,106.2 L 180.8,130.7 L 189.3,154.0 L 164.8,158.3 L 122.4,133.8 Z" fill="#82E9FF" />
            </g>
            <g id="hand-top-group">
              <path id="top-dark" d="M 98.0,100.0 L 98.0,60.0 L 120.0,38.0 L 142.0,60.0 L 142.0,100.0 Z" fill="#8C0020" />
              <path id="top-light" d="M 104.0,94.0 L 104.0,63.0 L 120.0,44.0 L 136.0,63.0 L 136.0,94.0 Z" fill="#FF0055" />
            </g>
            <circle id="center-dot-outer" cx="120.0" cy="114.0" r="34.6" fill="#950000" />
            <circle id="center-dot-inner" cx="120.0" cy="114.0" r="28.4" fill="#E00000" />
          </svg>
        </div>

        <div id="ketra-menu-row">
          <span id="ketra-menu-word">KetraWOS</span>
          <span id="ketra-menu-ver">1</span>
        </div>

        <div id="row-tcl">
          <svg id="tcl-logo-svg" width="44" height="14" viewBox="0 0 235 73">
            <path id="tcl-t" fill="#FFFFFF" d="M 0.0,3.0 L 0.0,22.0 L 26.0,22.0 L 27.0,23.0 L 27.0,69.0 L 50.0,69.0 L 50.0,23.0 L 51.0,22.0 L 76.0,22.0 L 76.0,3.0 Z" />
            <path id="tcl-c" fill="#FFFFFF" d="M 97.0,6.0 L 89.0,14.0 L 89.0,15.0 L 87.0,17.0 L 87.0,18.0 L 86.0,19.0 L 86.0,21.0 L 84.0,24.0 L 84.0,27.0 L 83.0,28.0 L 83.0,44.0 L 84.0,45.0 L 84.0,48.0 L 85.0,49.0 L 85.0,51.0 L 86.0,52.0 L 87.0,55.0 L 89.0,57.0 L 89.0,58.0 L 96.0,65.0 L 99.0,66.0 L 101.0,68.0 L 103.0,68.0 L 106.0,70.0 L 109.0,70.0 L 110.0,71.0 L 114.0,71.0 L 115.0,72.0 L 131.0,72.0 L 132.0,71.0 L 136.0,71.0 L 137.0,70.0 L 140.0,70.0 L 141.0,69.0 L 142.0,69.0 L 143.0,68.0 L 144.0,68.0 L 145.0,67.0 L 148.0,66.0 L 156.0,58.0 L 156.0,57.0 L 157.0,56.0 L 157.0,55.0 L 160.0,50.0 L 160.0,45.0 L 161.0,44.0 L 140.0,44.0 L 140.0,46.0 L 139.0,47.0 L 138.0,50.0 L 134.0,54.0 L 133.0,54.0 L 132.0,55.0 L 130.0,55.0 L 129.0,56.0 L 118.0,56.0 L 117.0,55.0 L 115.0,55.0 L 114.0,54.0 L 113.0,54.0 L 107.0,48.0 L 107.0,47.0 L 104.0,42.0 L 104.0,30.0 L 105.0,29.0 L 105.0,27.0 L 106.0,26.0 L 106.0,25.0 L 110.0,20.0 L 111.0,20.0 L 114.0,17.0 L 116.0,17.0 L 117.0,16.0 L 120.0,16.0 L 121.0,15.0 L 126.0,15.0 L 127.0,16.0 L 130.0,16.0 L 131.0,17.0 L 133.0,17.0 L 138.0,22.0 L 138.0,23.0 L 140.0,26.0 L 140.0,28.0 L 161.0,28.0 L 160.0,27.0 L 160.0,22.0 L 159.0,21.0 L 159.0,19.0 L 158.0,18.0 L 157.0,15.0 L 154.0,12.0 L 154.0,11.0 L 151.0,8.0 L 150.0,8.0 L 145.0,4.0 L 144.0,4.0 L 143.0,3.0 L 141.0,3.0 L 140.0,2.0 L 138.0,2.0 L 137.0,1.0 L 134.0,1.0 L 133.0,0.0 L 113.0,0.0 L 112.0,1.0 L 109.0,1.0 L 108.0,2.0 L 105.0,2.0 L 104.0,3.0 L 103.0,3.0 L 102.0,4.0 L 101.0,4.0 L 100.0,5.0 Z" />
            <path id="tcl-l" fill="#FFFFFF" d="M 174.0,3.0 L 174.0,69.0 L 234.0,69.0 L 234.0,52.0 L 197.0,52.0 L 196.0,51.0 L 196.0,3.0 Z" />
          </svg>
          <span id="tcl-label">TCL Original</span>
        </div>
      </div>
    </section>
  </div>
  <script>
    const SHAPES = {
      topDarkOrig:  "M 98.0,100.0 L 98.0,60.0 L 120.0,38.0 L 142.0,60.0 L 142.0,100.0 Z",
      topDarkHand:  "M 115.50,102.00 L 115.50,32.50 L 120.00,28.00 L 124.50,32.50 L 124.50,102.00 Z",
      topLightOrig: "M 104.0,94.0 L 104.0,63.0 L 120.0,44.0 L 136.0,63.0 L 136.0,94.0 Z",
      topLightHand: "M 117.05,100.00 L 117.05,33.14 L 120.00,30.19 L 122.95,33.14 L 122.95,100.00 Z",
      lbDarkOrig:   "M 125.8,136.1 L 75.5,165.1 L 45.5,157.0 L 53.5,127.0 L 103.8,98.0 Z",
      lbDarkHand:   "M 111.96,124.07 L 72.73,146.72 L 66.31,145.00 L 68.03,138.58 L 107.26,115.93 Z",
      lbLightOrig:  "M 117.6,133.8 L 75.2,158.3 L 50.7,154.0 L 59.1,130.7 L 101.6,106.2 Z",
      lbLightHand:  "M 109.45,123.73 L 72.51,145.06 L 68.20,143.90 L 69.36,139.60 L 106.30,118.27 Z",
      rbDarkOrig:   "M 136.2,98.0 L 186.4,127.0 L 194.5,157.0 L 164.4,165.1 L 114.2,136.1 Z",
      rbDarkHand:   "M 132.69,116.02 L 182.40,144.72 L 184.09,151.00 L 177.80,152.68 L 128.09,123.98 Z",
      rbLightOrig:  "M 138.4,106.2 L 180.8,130.7 L 189.3,154.0 L 164.8,158.3 L 122.4,133.8 Z",
      rbLightHand:  "M 133.65,118.36 L 181.07,145.74 L 182.19,149.90 L 178.02,151.02 L 130.60,123.64 Z"
    };

    const TEXT_WAYPOINTS = [
      [0.00, 114.0, -38.0, -92.0],
      [0.25, 152.0, -28.0, -56.0],
      [0.50, 178.0, -10.0, -28.0],
      [0.75, 192.0,  +7.0, -10.0],
      [1.00, 195.5, +16.0,   0.0]
    ];

    function evalCatmullRom(u) {
      const clamped = Math.max(0, Math.min(1, u));
      for (let i = 0; i < TEXT_WAYPOINTS.length - 1; i++) {
        const w1 = TEXT_WAYPOINTS[i];
        const w2 = TEXT_WAYPOINTS[i + 1];
        if (clamped <= w2[0] || i === TEXT_WAYPOINTS.length - 2) {
          const span = w2[0] - w1[0];
          const t = span > 0 ? (clamped - w1[0]) / span : 0;
          const w0 = TEXT_WAYPOINTS[Math.max(0, i - 1)];
          const w3 = TEXT_WAYPOINTS[Math.min(TEXT_WAYPOINTS.length - 1, i + 2)];
          const t2 = t * t;
          const t3 = t2 * t;
          const out = [0, 0, 0];
          for (let k = 1; k <= 3; k++) {
            const p0 = w0[k], p1 = w1[k], p2 = w2[k], p3 = w3[k];
            out[k - 1] = 0.5 * (
              (2 * p1) +
              (-p0 + p2) * t +
              (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
              (-p0 + 3 * p1 - 3 * p2 + p3) * t3
            );
          }
          return out;
        }
      }
      return [195.5, 16, 0];
    }

    const brandRow = document.getElementById("brand-row");
    const textAnim = { uIn: 0, uOut: 0 };

    function updateText3D() {
      const u = Math.max(0, Math.min(1, textAnim.uIn - textAnim.uOut));
      const [yc, zc, rx] = evalCatmullRom(u);
      const op = Math.max(0, Math.min(1, (u - 0.10) / 0.16));

      brandRow.style.transform =
        `translate3d(0px, ${yc.toFixed(2)}px, ${zc.toFixed(2)}px) rotateX(${rx.toFixed(2)}deg)`;
      brandRow.style.opacity = op.toFixed(3);
      brandRow.style.zIndex = zc < 0 ? "1" : "3";
    }

    updateText3D();

    gsap.set("#logo-wrap", { x: -45, y: -25, scale: 0.29, transformOrigin: "120px 114px" });

    const tl = gsap.timeline({ paused: true, onUpdate: updateText3D });

    tl.to("#ketra-menu-row", { opacity: 0, y: -6, duration: 0.34, ease: "power2.in" }, 0.24);
    tl.to("#row-tcl",        { opacity: 0, y: 8, scale: 0.96, duration: 0.34, ease: "power2.in" }, 0.24);
    tl.to("#logo-wrap",      { x: 0, y: 0, scale: 1, duration: 0.78, ease: "power3.inOut" }, 0.26);

    const T = 0.90;
    const MORPH_IN = 2.73;

    tl.fromTo("#top-dark",  { attr: { d: SHAPES.topDarkOrig } },  { attr: { d: SHAPES.topDarkHand },  duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#top-light", { attr: { d: SHAPES.topLightOrig } }, { attr: { d: SHAPES.topLightHand }, duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#lb-dark",   { attr: { d: SHAPES.lbDarkOrig } },   { attr: { d: SHAPES.lbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#lb-light",  { attr: { d: SHAPES.lbLightOrig } },  { attr: { d: SHAPES.lbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#rb-dark",   { attr: { d: SHAPES.rbDarkOrig } },   { attr: { d: SHAPES.rbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#rb-light",  { attr: { d: SHAPES.rbLightOrig } },  { attr: { d: SHAPES.rbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#center-dot-outer", { attr: { r: 34.6 } }, { attr: { r: 19.35 }, duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#center-dot-inner", { attr: { r: 28.4 } }, { attr: { r: 15.75 }, duration: MORPH_IN, ease: "sine.inOut" }, T + 0);

    tl.fromTo(textAnim, { uIn: 0 }, { uIn: 1, duration: 2.15, ease: "power1.inOut" }, T + 0.80);

    const SPIN_START = 0.73;
    const T1 = 3.33, T2 = 1.12, T3 = 2.80;
    const K_IN = 3.0;
    const K_OUT = 3.0;
    const DENOM = T1 / K_IN + T2 + T3 / K_OUT;
    const HANDS = [
      { id: "#hand-lb-group",  total:  360 },
      { id: "#hand-rb-group",  total:  720 },
      { id: "#hand-top-group", total: 1440 }
    ];
    for (const h of HANDS) {
      const a1 = h.total * (T1 / K_IN) / DENOM;
      const a2 = a1 + h.total * T2 / DENOM;
      tl.to(h.id, { rotation: a1,      svgOrigin: "120 114", duration: T1, ease: "power2.in" },  T + SPIN_START);
      tl.to(h.id, { rotation: a2,      svgOrigin: "120 114", duration: T2, ease: "none" },       T + SPIN_START + T1);
      tl.to(h.id, { rotation: h.total, svgOrigin: "120 114", duration: T3, ease: "power2.out" }, T + SPIN_START + T1 + T2);
    }

    const revShapeStart = T + SPIN_START + T1 + T2; // T + 5.18s
    const MORPH_OUT = 2.90;

    tl.fromTo(textAnim, { uOut: 0 }, { uOut: 1, duration: 2.05, ease: "power1.inOut" }, revShapeStart);

    tl.to("#top-dark",  { attr: { d: SHAPES.topDarkOrig },  duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#top-light", { attr: { d: SHAPES.topLightOrig }, duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#lb-dark",   { attr: { d: SHAPES.lbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#lb-light",  { attr: { d: SHAPES.lbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#rb-dark",   { attr: { d: SHAPES.rbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#rb-light",  { attr: { d: SHAPES.rbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#center-dot-outer", { attr: { r: 34.6 }, duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to("#center-dot-inner", { attr: { r: 28.4 }, duration: MORPH_OUT, ease: "sine.inOut" }, revShapeStart);
    tl.to({}, { duration: 0.17 }, revShapeStart + MORPH_OUT);

    window.__timelines = window.__timelines || {};
    window.__timelines["ketrawos-dualboot-ketra"] = tl;
  </script>
</body>
</html>
EOF

# --- PROJE 3: Dual Boot -> TCL Original (1.7s Kısa Video) ---
cat <<'EOF' > "$TCL_DIR/index.html"
<!doctype html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=240, height=240" />
  <title>KetraWOS — Dual Boot TCL Original (240x240)</title>
  <script src="https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js"></script>
  <style>
    @font-face {
      font-family: "Lexend";
      src: url("assets/fonts/lexend.woff2") format("woff2");
      font-weight: 700;
      font-style: normal;
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; width: 240px; height: 240px; overflow: hidden; background: #000000; }
    #root { position: relative; width: 100%; height: 100%; overflow: hidden; background: #000000; font-family: "Lexend", sans-serif; }
    .clip { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; }
    #tclboot-stage { position: relative; width: 240px; height: 240px; }
    #logo-wrap { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #logo-svg { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #ketra-menu-row { position: absolute; top: 76px; left: 104px; height: 20px; display: flex; align-items: center; gap: 5px; pointer-events: none; }
    #ketra-menu-word { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #ketra-menu-ver { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #tcl-logo-wrap { position: absolute; top: 99.5px; left: 54px; width: 132px; height: 41px; pointer-events: none; }
    #tcl-logo-svg { display: block; width: 132px; height: 41px; }
    #tcl-label { position: absolute; top: 138px; left: 105px; width: 82px; height: 20px; display: flex; align-items: center; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #e5e7eb; white-space: nowrap; pointer-events: none; }
  </style>
</head>
<body>
  <div id="root" data-composition-id="ketrawos-dualboot-tcl" data-start="0" data-duration="1.7" data-width="240" data-height="240">
    <section id="tclboot-clip" class="clip" data-start="0" data-duration="1.7" data-track-index="1">
      <div id="tclboot-stage">
        <div id="logo-wrap">
          <svg id="logo-svg" viewBox="0 0 240 240" width="240" height="240">
            <path id="top-dark" d="M 98.0,100.0 L 98.0,60.0 L 120.0,38.0 L 142.0,60.0 L 142.0,100.0 Z" fill="#8C0020" />
            <path id="top-light" d="M 104.0,94.0 L 104.0,63.0 L 120.0,44.0 L 136.0,63.0 L 136.0,94.0 Z" fill="#FF0055" />
            <path id="lb-dark" d="M 125.8,136.1 L 75.5,165.1 L 45.5,157.0 L 53.5,127.0 L 103.8,98.0 Z" fill="#8A5A00" />
            <path id="lb-light" d="M 117.6,133.8 L 75.2,158.3 L 50.7,154.0 L 59.1,130.7 L 101.6,106.2 Z" fill="#DD9500" />
            <path id="rb-dark" d="M 136.2,98.0 L 186.4,127.0 L 194.5,157.0 L 164.4,165.1 L 114.2,136.1 Z" fill="#008CAA" />
            <path id="rb-light" d="M 138.4,106.2 L 180.8,130.7 L 189.3,154.0 L 164.8,158.3 L 122.4,133.8 Z" fill="#82E9FF" />
            <circle id="center-dot-outer" cx="120.0" cy="114.0" r="34.6" fill="#950000" />
            <circle id="center-dot-inner" cx="120.0" cy="114.0" r="28.4" fill="#E00000" />
          </svg>
        </div>

        <div id="ketra-menu-row">
          <span id="ketra-menu-word">KetraWOS</span>
          <span id="ketra-menu-ver">1</span>
        </div>

        <div id="tcl-logo-wrap">
          <svg id="tcl-logo-svg" width="132" height="41" viewBox="0 0 235 73">
            <path id="tcl-t" fill="#FFFFFF" d="M 0.0,3.0 L 0.0,22.0 L 26.0,22.0 L 27.0,23.0 L 27.0,69.0 L 50.0,69.0 L 50.0,23.0 L 51.0,22.0 L 76.0,22.0 L 76.0,3.0 Z" />
            <path id="tcl-c" fill="#FFFFFF" d="M 97.0,6.0 L 89.0,14.0 L 89.0,15.0 L 87.0,17.0 L 87.0,18.0 L 86.0,19.0 L 86.0,21.0 L 84.0,24.0 L 84.0,27.0 L 83.0,28.0 L 83.0,44.0 L 84.0,45.0 L 84.0,48.0 L 85.0,49.0 L 85.0,51.0 L 86.0,52.0 L 87.0,55.0 L 89.0,57.0 L 89.0,58.0 L 96.0,65.0 L 99.0,66.0 L 101.0,68.0 L 103.0,68.0 L 106.0,70.0 L 109.0,70.0 L 110.0,71.0 L 114.0,71.0 L 115.0,72.0 L 131.0,72.0 L 132.0,71.0 L 136.0,71.0 L 137.0,70.0 L 140.0,70.0 L 141.0,69.0 L 142.0,69.0 L 143.0,68.0 L 144.0,68.0 L 145.0,67.0 L 148.0,66.0 L 156.0,58.0 L 156.0,57.0 L 157.0,56.0 L 157.0,55.0 L 160.0,50.0 L 160.0,45.0 L 161.0,44.0 L 140.0,44.0 L 140.0,46.0 L 139.0,47.0 L 138.0,50.0 L 134.0,54.0 L 133.0,54.0 L 132.0,55.0 L 130.0,55.0 L 129.0,56.0 L 118.0,56.0 L 117.0,55.0 L 115.0,55.0 L 114.0,54.0 L 113.0,54.0 L 107.0,48.0 L 107.0,47.0 L 104.0,42.0 L 104.0,30.0 L 105.0,29.0 L 105.0,27.0 L 106.0,26.0 L 106.0,25.0 L 110.0,20.0 L 111.0,20.0 L 114.0,17.0 L 116.0,17.0 L 117.0,16.0 L 120.0,16.0 L 121.0,15.0 L 126.0,15.0 L 127.0,16.0 L 130.0,16.0 L 131.0,17.0 L 133.0,17.0 L 138.0,22.0 L 138.0,23.0 L 140.0,26.0 L 140.0,28.0 L 161.0,28.0 L 160.0,27.0 L 160.0,22.0 L 159.0,21.0 L 159.0,19.0 L 158.0,18.0 L 157.0,15.0 L 154.0,12.0 L 154.0,11.0 L 151.0,8.0 L 150.0,8.0 L 145.0,4.0 L 144.0,4.0 L 143.0,3.0 L 141.0,3.0 L 140.0,2.0 L 138.0,2.0 L 137.0,1.0 L 134.0,1.0 L 133.0,0.0 L 113.0,0.0 L 112.0,1.0 L 109.0,1.0 L 108.0,2.0 L 105.0,2.0 L 104.0,3.0 L 103.0,3.0 L 102.0,4.0 L 101.0,4.0 L 100.0,5.0 Z" />
            <path id="tcl-l" fill="#FFFFFF" d="M 174.0,3.0 L 174.0,69.0 L 234.0,69.0 L 234.0,52.0 L 197.0,52.0 L 196.0,51.0 L 196.0,3.0 Z" />
          </svg>
        </div>

        <span id="tcl-label">TCL Original</span>
      </div>
    </section>
  </div>
  <script>
    gsap.set("#logo-wrap",     { x: -45, y: -25, scale: 0.29, transformOrigin: "120px 114px" });
    gsap.set("#tcl-logo-wrap", { x: -45, y: 28, scale: 0.333, transformOrigin: "center center" });

    const tl = gsap.timeline({ paused: true });
    tl.to("#logo-wrap",      { opacity: 0, y: -31, duration: 0.35, ease: "sine.inOut" }, 0.3);
    tl.to("#ketra-menu-row", { opacity: 0, y: -6,  duration: 0.35, ease: "sine.inOut" }, 0.3);
    tl.to("#tcl-label",      { opacity: 0, x: 6,   duration: 0.3,  ease: "sine.inOut" }, 0.3);
    tl.to("#tcl-logo-wrap",  { x: 0, y: 0, scale: 1, duration: 0.7, ease: "power3.inOut" }, 0.35);

    window.__timelines = window.__timelines || {};
    window.__timelines["ketrawos-dualboot-tcl"] = tl;
  </script>
</body>
</html>
EOF

# 5. HTML Güvenlik Politikası + HyperFrames Lint & Check
log "5/6 — HTML güvenlik politikası, lint ve check doğrulaması yapılıyor..."
node -e '
  const fs = require("fs");
  const allowed = new Set([
    "https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js",
    "http://www.w3.org/2000/svg"
  ]);
  for (const file of process.argv.slice(1)) {
    const html = fs.readFileSync(file, "utf8");
    const urls = html.match(/https?:\/\/[^\s"\x27<>]+/g) || [];
    for (const u of urls) {
      if (!allowed.has(u)) {
        console.error("İzin verilmeyen dış kaynak (" + file + "): " + u);
        process.exit(1);
      }
    }
  }
' "$MORPH_DIR/index.html" "$KETRA_DIR/index.html" "$TCL_DIR/index.html"
ok "HTML dış kaynak politikası doğrulandı."

"$HF_BIN" lint "$MORPH_DIR"
"$HF_BIN" check "$MORPH_DIR"
"$HF_BIN" lint "$KETRA_DIR"
"$HF_BIN" check "$KETRA_DIR"
"$HF_BIN" lint "$TCL_DIR"
"$HF_BIN" check "$TCL_DIR"
ok "Tüm 3 proje lint ve check kontrolünden geçti."

# 6. Tüm 3 Videoyu Render Etme (60fps)
log "6/6 — Tüm 3 video (240x240, 60fps) render ediliyor..."
"$HF_BIN" render "$MORPH_DIR" --fps 60 --output "$OUT_DIR/ketrawos-logo-morph-240x240.mp4"
"$HF_BIN" render "$KETRA_DIR" --fps 60 --output "$OUT_DIR/ketrawos-dualboot-ketra-240x240.mp4"
"$HF_BIN" render "$TCL_DIR"   --fps 60 --output "$OUT_DIR/ketrawos-dualboot-tcl-240x240.mp4"

log "TAMAMLANDI! Tüm 3 video başarıyla oluşturuldu:"
ls -lh \
  "$OUT_DIR/ketrawos-logo-morph-240x240.mp4" \
  "$OUT_DIR/ketrawos-dualboot-ketra-240x240.mp4" \
  "$OUT_DIR/ketrawos-dualboot-tcl-240x240.mp4"
