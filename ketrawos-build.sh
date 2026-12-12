#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# KetraWOS 1 — Gerçek 3D WebGL Konik Halka (Three.js + Lexend Bold TTF)
# Tüm 3 Videoyu Üreten Birleşik HyperFrames Betiği (240x240, 60fps)
# Çıktılar:
#   1) boot.mp4           ( 8.25s — Kristal <-> Saat + Sabitlenmiş 3D Alt Yay Halka)
#   2) dualboot_ketra.mp4 ( 9.49s — Dual Boot TCL Menüsü + Kristal -> 3D Alt Yay Halka)
#   3) tostock.mp4        ( 1.88s — Dual Boot: Kısa TCL Original)
# ==============================================================================

WORKDIR="$(pwd)/ketrawos-workspace"
MORPH_DIR="$WORKDIR/projects/boot"
KETRA_DIR="$WORKDIR/projects/dualboot_ketra"
TCL_DIR="$WORKDIR/projects/tostock"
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

# 2. HyperFrames ve Three.js (0.172.0) Kurulumu
log "2/6 — HyperFrames ve Three.js kuruluyor ($WORKDIR)..."
mkdir -p \
  "$WORKDIR" \
  "$MORPH_DIR/assets/fonts" "$MORPH_DIR/assets/js" "$MORPH_DIR/assets/three" \
  "$KETRA_DIR/assets/fonts" "$KETRA_DIR/assets/js" "$KETRA_DIR/assets/three" \
  "$TCL_DIR/assets/fonts"   "$TCL_DIR/assets/js" \
  "$OUT_DIR"
cd "$WORKDIR"

if [ ! -f "$WORKDIR/package.json" ]; then
  npm init -y >/dev/null
fi

npm install --no-fund hyperframes three@0.172.0
[ -x "$HF_BIN" ] || fail "HyperFrames kurulamadı: $HF_BIN"
[ -d "$WORKDIR/node_modules/three" ] || fail "Three.js 0.172.0 kurulamadı."
ok "HyperFrames ve Three.js 0.172.0 kuruldu."

# 3. Güvenlik, Ortam, Three.js, GSAP ve Lexend Font Hazırlığı
log "3/6 — Güvenlik, ortam, Three.js modülleri, GSAP ve Lexend fontları doğrulanıyor..."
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

# GSAP 3.14.2 + Lexend 700 (WOFF2) + Lexend Bold 700 (TTF/WOFF) indirip yerelleştir
node -e '
  const fs = require("fs");
  const path = require("path");
  const { createHash } = require("crypto");

  const [morphDir, ketraDir, tclDir] = process.argv.slice(1);

  function writeAll(relPath, buf) {
    for (const dir of [morphDir, ketraDir, tclDir]) {
      const out = path.join(dir, relPath);
      fs.mkdirSync(path.dirname(out), { recursive: true });
      fs.writeFileSync(out, buf);
    }
  }

  function isValidTtfOrWoff(buf) {
    if (!buf || buf.length < 16) return false;
    const tag4 = buf.subarray(0, 4).toString("ascii");
    const hex4 = buf.subarray(0, 4).toString("hex");
    return hex4 === "00010000" || tag4 === "true" || tag4 === "OTTO" || tag4 === "wOFF";
  }

  async function fetchGoogleFontsCssFont(cssUrl, ua, extRegex) {
    const res = await fetch(cssUrl, { headers: { "User-Agent": ua } });
    if (!res.ok) throw new Error("CSS HTTP " + res.status);
    const cssText = await res.text();
    const matches = [...cssText.matchAll(extRegex)];
    if (!matches.length) throw new Error("CSS içinde font URL bulunamadı");
    const fontUrl = matches[matches.length - 1][1];
    const fRes = await fetch(fontUrl);
    if (!fRes.ok) throw new Error("Font HTTP " + fRes.status);
    return Buffer.from(await fRes.arrayBuffer());
  }

  (async () => {
    // 1) GSAP 3.14.2
    const gsapUrl = "https://cdn.jsdelivr.net/npm/gsap@3.14.2/dist/gsap.min.js";
    const gRes = await fetch(gsapUrl);
    if (!gRes.ok) throw new Error("GSAP HTTP " + gRes.status);
    const gBody = await gRes.text();
    if (!gBody.includes("GSAP") && !gBody.includes("GreenSock")) {
      throw new Error("Beklenmeyen GSAP içeriği");
    }
    console.log("GSAP SHA-256: " + createHash("sha256").update(gBody).digest("hex"));
    writeAll("assets/js/gsap.min.js", Buffer.from(gBody, "utf8"));

    // 2) Lexend 700 WOFF2 (Dual Boot menü yazıları için)
    const woff2Buf = await fetchGoogleFontsCssFont(
      "https://fonts.googleapis.com/css2?family=Lexend:wght@700&display=swap",
      "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36",
      /url\((https:\/\/fonts\.gstatic\.com\/[^)]+\.woff2)\)/g
    );
    if (woff2Buf.subarray(0, 4).toString("ascii") !== "wOF2") {
      throw new Error("Geçersiz WOFF2 font başlığı");
    }
    writeAll("assets/fonts/lexend.woff2", woff2Buf);
    console.log("Lexend 700 woff2 doğrulandı (" + woff2Buf.length + " bayt).");

    // 3) Lexend Bold 700 TTF/WOFF (Three.js TTFLoader 3D geometri için)
    let ttfBuf = null;
    const ttfCandidates = [
      async () => {
        const r = await fetch("https://cdn.jsdelivr.net/gh/googlefonts/lexend@main/fonts/lexend/ttf/Lexend-Bold.ttf");
        if (!r.ok) throw new Error("HTTP " + r.status);
        return Buffer.from(await r.arrayBuffer());
      },
      async () => fetchGoogleFontsCssFont(
        "https://fonts.googleapis.com/css2?family=Lexend:wght@700&display=swap",
        "curl/8.5.0",
        /url\((https:\/\/fonts\.gstatic\.com\/[^)]+\.(?:ttf|otf))\)/g
      ),
      async () => {
        const r = await fetch("https://cdn.jsdelivr.net/npm/@fontsource/lexend@5.3.0/files/lexend-latin-700-normal.woff");
        if (!r.ok) throw new Error("HTTP " + r.status);
        return Buffer.from(await r.arrayBuffer());
      },
      async () => {
        const r = await fetch("https://cdn.jsdelivr.net/gh/googlefonts/lexend@main/fonts/lexend/ttf/Lexend-SemiBold.ttf");
        if (!r.ok) throw new Error("HTTP " + r.status);
        return Buffer.from(await r.arrayBuffer());
      },
      async () => {
        const r = await fetch("https://cdn.jsdelivr.net/gh/googlefonts/lexend@main/fonts/lexend/ttf/Lexend-ExtraBold.ttf");
        if (!r.ok) throw new Error("HTTP " + r.status);
        return Buffer.from(await r.arrayBuffer());
      }
    ];

    for (const getFont of ttfCandidates) {
      try {
        const cand = await getFont();
        if (isValidTtfOrWoff(cand)) {
          ttfBuf = cand;
          break;
        }
      } catch (_) {}
    }
    if (!ttfBuf) throw new Error("Lexend Bold TTF/WOFF indirilemedi.");

    for (const dir of [morphDir, ketraDir]) {
      const out = path.join(dir, "assets/fonts/Lexend-Bold.ttf");
      fs.mkdirSync(path.dirname(out), { recursive: true });
      fs.writeFileSync(out, ttfBuf);
    }
    console.log("Lexend Bold 700 TTF/WOFF doğrulandı (" + ttfBuf.length + " bayt, SHA-256: " + createHash("sha256").update(ttfBuf).digest("hex").slice(0, 16) + "...).");
  })().catch((err) => {
    console.error("Varlık doğrulama hatası:", err.message);
    process.exit(1);
  });
' "$MORPH_DIR" "$KETRA_DIR" "$TCL_DIR"

# Three.js 0.172.0 modüllerini node_modules/three içinden proje klasörlerine yerelleştir
node -e '
  const fs = require("fs");
  const path = require("path");

  const [threeRoot, morphDir, ketraDir] = process.argv.slice(1);
  const entries = [
    "build/three.module.js",
    "examples/jsm/loaders/TTFLoader.js",
    "examples/jsm/loaders/FontLoader.js",
    "examples/jsm/geometries/TextGeometry.js"
  ];
  const extraFiles = [
    "examples/fonts/helvetiker_bold.typeface.json"
  ];

  const visited = new Set();
  const queue = [...entries];
  const importRe = /(?:^|[;\r\n])\s*(?:import|export)\s+(?:[^;"\x27\r\n]*(?:\r?\n[^;"\x27\r\n]*)*?\s+from\s+)?["\x27](\.[^"\x27\r\n]+\.m?js)["\x27]|import\s*\(\s*["\x27](\.[^"\x27\r\n]+\.m?js)["\x27]\s*\)/g;

  while (queue.length) {
    const rel = queue.shift().replace(/\\/g, "/");
    if (visited.has(rel)) continue;
    const abs = path.join(threeRoot, rel);
    if (!fs.existsSync(abs)) {
      throw new Error("Eksik Three.js dosyası: " + abs);
    }
    visited.add(rel);
    const code = fs.readFileSync(abs, "utf8");
    importRe.lastIndex = 0;
    let m;
    while ((m = importRe.exec(code)) !== null) {
      const spec = m[1] || m[2];
      if (!spec) continue;
      const nextRel = path.posix.normalize(path.posix.join(path.posix.dirname(rel), spec));
      if (!visited.has(nextRel) && fs.existsSync(path.join(threeRoot, nextRel))) {
        queue.push(nextRel);
      }
    }
  }

  for (const extra of extraFiles) {
    if (fs.existsSync(path.join(threeRoot, extra))) visited.add(extra);
  }

  for (const targetProject of [morphDir, ketraDir]) {
    for (const rel of visited) {
      const src = path.join(threeRoot, rel);
      const dst = path.join(targetProject, "assets/three", rel);
      fs.mkdirSync(path.dirname(dst), { recursive: true });
      fs.copyFileSync(src, dst);
    }
  }
  console.log("Three.js yerel modül sayısı: " + visited.size);
' "$WORKDIR/node_modules/three" "$MORPH_DIR" "$KETRA_DIR"
ok "GSAP, Three.js modülleri ve Lexend fontları güvenle yerelleştirildi."

# 4. Tüm 3 Kompozisyon Dosyasını Oluşturma
log "4/6 — 3 video projesi oluşturuluyor..."

# --- PROJE 1: boot.mp4 (8.25s — Sabitlenmiş 3D Alt Yay Konik Halka + Bölünmüş Kristal Katmanı) ---
cat <<'EOF' > "$MORPH_DIR/index.html"
<!doctype html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=240, height=240" />
  <title>KetraWOS 1 — boot (240x240)</title>
  <script src="assets/js/gsap.min.js"></script>
  <script type="importmap">
    {
      "imports": {
        "three": "./assets/three/build/three.module.js",
        "three/addons/": "./assets/three/examples/jsm/"
      }
    }
  </script>
  <style>
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; width: 240px; height: 240px; overflow: hidden; background: #000000; }
    #root { position: relative; width: 100%; height: 100%; overflow: hidden; background: #000000; }
    .clip { position: absolute; inset: 0; width: 240px; height: 240px; }
    #scene-3d { position: relative; width: 240px; height: 240px; background: #000000; }
    #gl-3d { position: absolute; inset: 0; width: 100%; height: 100%; pointer-events: none; z-index: 1; filter: blur(0px); }
    #logo-wrap, #logo-front-wrap { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #logo-wrap { z-index: 2; }
    #logo-front-wrap { z-index: 4; }
    #logo-svg, #logo-front-svg { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
  </style>
</head>
<body>
  <div id="root" data-composition-id="boot" data-start="0" data-duration="8.25" data-width="240" data-height="240">
    <section id="morph-clip" class="clip" data-start="0" data-duration="8.25" data-track-index="1">
      <div id="scene-3d">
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
          </svg>
        </div>

        <div id="logo-front-wrap">
          <svg id="logo-front-svg" viewBox="0 0 240 240" width="240" height="240">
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

  <script type="module">
    import * as THREE from "three";
    import { TTFLoader } from "three/addons/loaders/TTFLoader.js";
    import { Font, FontLoader } from "three/addons/loaders/FontLoader.js";
    import { TextGeometry } from "three/addons/geometries/TextGeometry.js";

    const COMP_ID = "boot";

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

    // Sabitlenmiş 3D Alt Yay (Konik Halka)
    const CFG = {
      mode: "orbit3d",
      startY: 114,
      startZ: -48,
      endZ: 16,
      rx0: -92,
      ry0: 0,
      rz0: 0,
      perspD: 195,
      sc0: 1.00,
      inStart: 0.80,
      inDur: 1.95,
      blur0: 0,
      ls0: -0.01,
      depth3d: 0.0,
      ease: "power1.inOut",
      rxRing: 96,
      rzRing: 86,
      dropY: 23,
      ringY: 150,
      coneTiltDeg: -20,
      arcSpanDeg: 68,
      centerFlat: 0,
      centerTight: 0,
      slowK: 0.14,
      textScale: 0.91,
      charSpread: -0.24,
      textDur: 6.05,
      textDepth3d: 1.4,
      emissiveInt: 0.85,
      fadeWin: 1,
      backBlur: 5.8,
      textColor: "#ffffff",
      sideColor: "#616161",
      crystalLayer: "auto"
    };

    const scene3d = document.getElementById("scene-3d");
    const glCanvas = document.createElement("canvas");
    glCanvas.id = "gl-3d";
    scene3d.prepend(glCanvas);

    const renderer = new THREE.WebGLRenderer({
      canvas: glCanvas,
      alpha: true,
      antialias: true,
      preserveDrawingBuffer: true,
      powerPreference: "high-performance"
    });
    renderer.setClearColor(0x000000, 0);
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.18;
    renderer.setPixelRatio(Math.max(2, Math.min(window.devicePixelRatio || 1, 2)));
    renderer.setSize(240, 240, false);

    const scene = new THREE.Scene();
    const camera = new THREE.PerspectiveCamera(45, 1, 1, 2000);
    camera.fov = (2 * Math.atan(120 / CFG.perspD) * 180) / Math.PI;
    camera.position.set(0, 0, CFG.perspD);
    camera.setViewOffset(240, 240, 0, 6, 240, 240);
    camera.updateProjectionMatrix();

    scene.add(new THREE.AmbientLight(0xdce6f5, 0.75));
    const keyLight = new THREE.DirectionalLight(0xffffff, 2.75);
    keyLight.position.set(-48, 88, 115);
    scene.add(keyLight);

    const fillLight = new THREE.DirectionalLight(0x9ec5ff, 1.05);
    fillLight.position.set(65, 25, 70);
    scene.add(fillLight);

    const rimLight = new THREE.DirectionalLight(0xff80b0, 0.90);
    rimLight.position.set(55, -55, 28);
    scene.add(rimLight);

    const frontMat = new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      emissive: 0xffffff,
      emissiveIntensity: 0.85,
      roughness: 0.18,
      metalness: 0.04,
      side: THREE.DoubleSide
    });
    const sideMat = new THREE.MeshStandardMaterial({
      color: 0x616161,
      emissive: 0x616161,
      emissiveIntensity: 0.42,
      roughness: 0.20,
      metalness: 0.42,
      side: THREE.DoubleSide
    });

    const textGroup = new THREE.Group();
    const fitGroup = new THREE.Group();
    textGroup.add(fitGroup);
    scene.add(textGroup);

    const charEntries = [];
    let threeReady = false;
    let baseTextWidth = 86;

    async function loadLexendFont() {
      const ttfLoader = new TTFLoader();
      try {
        const data = await ttfLoader.loadAsync("./assets/fonts/Lexend-Bold.ttf");
        return new Font(data);
      } catch (_) {
        const fl = new FontLoader();
        return await fl.loadAsync("./assets/three/examples/fonts/helvetiker_bold.typeface.json");
      }
    }

    function build3DTextMeshes(font) {
      const BUILD_SIZE = 10.0;
      const scaleFactor = BUILD_SIZE / font.data.resolution;
      const chars = "KetraWOS 1".split("");
      let cursorX = 0;

      const temp = [];
      let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;

      for (const ch of chars) {
        if (ch === " ") {
          const sp = ((font.data.glyphs[" "] && font.data.glyphs[" "].ha) || 300) * scaleFactor;
          cursorX += sp + 1.35;
          continue;
        }
        const geo = new TextGeometry(ch, {
          font: font,
          size: BUILD_SIZE,
          depth: 1.0,
          curveSegments: 14,
          bevelEnabled: true,
          bevelThickness: 0.14,
          bevelSize: 0.02,
          bevelSegments: 4
        });
        geo.translate(0, 0, -0.57);
        geo.computeBoundingBox();
        const bb = geo.boundingBox;

        const mFront = frontMat.clone();
        const mSide  = sideMat.clone();
        const mesh = new THREE.Mesh(geo, [mFront, mSide]);
        mesh.position.x = cursorX;
        fitGroup.add(mesh);

        minX = Math.min(minX, cursorX + bb.min.x);
        maxX = Math.max(maxX, cursorX + bb.max.x);
        minY = Math.min(minY, bb.min.y);
        maxY = Math.max(maxY, bb.max.y);

        temp.push({ mesh, mFront, mSide, rawX: cursorX });
        const adv = ((font.data.glyphs[ch] && font.data.glyphs[ch].ha) || 600) * scaleFactor;
        cursorX += adv;
      }

      baseTextWidth = Math.max(1, maxX - minX);
      const cx = (minX + maxX) / 2;
      const cy = (minY + maxY) / 2;

      temp.forEach((item, idx) => {
        item.baseX = item.rawX - cx;
        item.baseY = -cy;
        item.index = idx;
        item.mesh.position.set(item.baseX, item.baseY, 0);
        charEntries.push(item);
      });

      threeReady = true;
      updateTextStyle();
    }

    const textAnim = { uIn: 0, uOut: 0 };

    function updateTextStyle(uOverride = null) {
      if (!threeReady) return;

      const u = uOverride !== null ? uOverride : Math.max(0, Math.min(1, textAnim.uIn - textAnim.uOut));
      const D = CFG.perspD;
      const invP = (D - CFG.endZ) / D;
      const normScale = (88.0 * invP) / baseTextWidth;
      fitGroup.scale.set(normScale, normScale, 1);

      const n = charEntries.length;
      const mid = (n - 1) / 2;

      const zDepthScale = Math.max(0.001, CFG.textDepth3d);
      const isFlat = CFG.textDepth3d <= 0.02;
      charEntries.forEach((c) => {
        c.mesh.scale.set(1, 1, zDepthScale);
        c.mFront.color.set(CFG.textColor);
        c.mFront.emissive.set(CFG.textColor);
        c.mFront.emissiveIntensity = isFlat ? 1.0 : CFG.emissiveInt;
        if (c.mSide) {
          c.mSide.color.set(isFlat ? CFG.textColor : CFG.sideColor);
          c.mSide.emissive.set(isFlat ? CFG.textColor : CFG.sideColor);
          c.mSide.emissiveIntensity = isFlat ? 1.0 : 0.65;
        }
        c.mesh.visible = true;
      });

      const R = CFG.rxRing;
      const Rz = R * (CFG.rzRing / 100.0);
      const rxLocal = R / normScale;
      const rzLocal = Rz / normScale;
      const ringTiltRad = THREE.MathUtils.degToRad(CFG.dropY);

      const d = 2.0 * u - 1.0;
      const k = CFG.slowK;
      const p = 0.5 + 0.5 * (k * d + (1.0 - k) * d * d * d);
      const orbit = -Math.PI + 2.0 * Math.PI * p;

      const centerFactor = Math.exp(-Math.pow(orbit / 0.65, 2));
      const baseArc = THREE.MathUtils.degToRad(CFG.arcSpanDeg);
      const arcSpan = baseArc * (1.0 - (CFG.centerTight / 100.0) * centerFactor);
      const baseTilt = THREE.MathUtils.degToRad(CFG.coneTiltDeg);
      const coneTilt = baseTilt * (1.0 - (CFG.centerFlat / 100.0) * centerFactor);
      const rotScale = 1.0 - 0.50 * (CFG.centerFlat / 100.0) * centerFactor;

      const yc = CFG.ringY - 2.0 * centerFactor;
      const xc = 0;
      const zc = 0;
      const rx = -CFG.dropY;
      const sc = CFG.textScale;

      const zDepthCheck = Rz * Math.cos(orbit) * Math.cos(ringTiltRad);

      const fw = Math.max(0.01, CFG.fadeWin / 100.0);
      const opIn = Math.max(0, Math.min(1, u / fw));
      const opOut = Math.max(0, Math.min(1, (1.0 - u) / fw));
      const opRaw = u <= 0.001 || u >= 0.999 ? 0 : Math.min(opIn, opOut);
      const op = opRaw * opRaw * (3 - 2 * opRaw);

      charEntries.forEach((c, i) => {
        const frac = n > 1 ? (c.baseX / (baseTextWidth * 0.5)) : 0;
        const extra = (i - mid) * CFG.charSpread * 0.08;
        const angle = orbit + frac * (arcSpan * 0.5) + extra;

        const px = rxLocal * Math.sin(angle);
        const pz = rzLocal * Math.cos(angle);
        const py = c.baseY;

        c.mesh.position.set(px, py, pz);
        c.mesh.rotation.set(coneTilt, angle * rotScale, 0, "YXZ");
      });

      const tr = op < 0.995;
      charEntries.forEach((c) => {
        c.mFront.transparent = tr; c.mFront.depthWrite = !tr; c.mFront.opacity = op;
        if (c.mSide) { c.mSide.transparent = tr; c.mSide.depthWrite = !tr; c.mSide.opacity = op; }
      });

      let blurPx = 0;
      if (CFG.backBlur > 0 && zDepthCheck < 0) {
        const backFrac = Math.min(1, -zDepthCheck / Math.max(1, CFG.rxRing * 0.85));
        blurPx += backFrac * CFG.backBlur;
      }
      glCanvas.style.filter = blurPx > 0.05 ? `blur(${blurPx.toFixed(2)}px)` : "blur(0px)";

      textGroup.visible = op > 0.005;
      textGroup.position.set(xc, -(yc - 114), zc);
      textGroup.rotation.set(THREE.MathUtils.degToRad(-rx), 0, 0, "XYZ");
      textGroup.scale.set(sc, sc, sc);

      if (zDepthCheck < 0) {
        glCanvas.style.zIndex = "1";
      } else if (u > 0.55 || textAnim.uOut > 0) {
        glCanvas.style.zIndex = "3";
      } else {
        glCanvas.style.zIndex = "5";
      }
      renderer.render(scene, camera);
    }

    gsap.set(["#hand-lb-group", "#hand-rb-group", "#hand-top-group"], { rotation: 0, svgOrigin: "120 114" });

    const tl = gsap.timeline({ paused: true, onUpdate: () => updateTextStyle() });

    const MORPH_IN = 2.73;
    tl.fromTo("#top-dark",  { attr: { d: SHAPES.topDarkOrig } },  { attr: { d: SHAPES.topDarkHand },  duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#top-light", { attr: { d: SHAPES.topLightOrig } }, { attr: { d: SHAPES.topLightHand }, duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#lb-dark",   { attr: { d: SHAPES.lbDarkOrig } },   { attr: { d: SHAPES.lbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#lb-light",  { attr: { d: SHAPES.lbLightOrig } },  { attr: { d: SHAPES.lbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#rb-dark",   { attr: { d: SHAPES.rbDarkOrig } },   { attr: { d: SHAPES.rbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#rb-light",  { attr: { d: SHAPES.rbLightOrig } },  { attr: { d: SHAPES.rbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#center-dot-outer", { attr: { r: 34.6 } }, { attr: { r: 17.42 }, duration: MORPH_IN, ease: "sine.inOut" }, 0);
    tl.fromTo("#center-dot-inner", { attr: { r: 28.4 } }, { attr: { r: 14.18 }, duration: MORPH_IN, ease: "sine.inOut" }, 0);

    tl.fromTo(textAnim, { uIn: 0 }, { uIn: 1, duration: CFG.textDur, ease: "none" }, CFG.inStart);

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

    tl.fromTo("#top-dark",  { attr: { d: SHAPES.topDarkHand } },  { attr: { d: SHAPES.topDarkOrig },  duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#top-light", { attr: { d: SHAPES.topLightHand } }, { attr: { d: SHAPES.topLightOrig }, duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#lb-dark",   { attr: { d: SHAPES.lbDarkHand } },   { attr: { d: SHAPES.lbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#lb-light",  { attr: { d: SHAPES.lbLightHand } },  { attr: { d: SHAPES.lbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#rb-dark",   { attr: { d: SHAPES.rbDarkHand } },   { attr: { d: SHAPES.rbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#rb-light",  { attr: { d: SHAPES.rbLightHand } },  { attr: { d: SHAPES.rbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#center-dot-outer", { attr: { r: 17.42 } }, { attr: { r: 34.6 }, duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#center-dot-inner", { attr: { r: 14.18 } }, { attr: { r: 28.4 }, duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.to({}, { duration: 0.17 }, revShapeStart + MORPH_OUT);

    window.addEventListener("hf-seek", (event) => {
      const d = event && event.detail;
      if (d && typeof d.time === "number") {
        tl.totalTime(Math.min(d.time, tl.totalDuration()), true);
      }
      updateTextStyle();
    });

    window.__timelines = window.__timelines || {};
    window.__timelines[COMP_ID] = tl;

    async function warmGpu() {
      if (typeof renderer.compileAsync === "function") {
        try { await renderer.compileAsync(scene, camera); } catch (_) {}
      }
      for (const u of [0.15, 0.50, 0.70, 0.90]) {
        updateTextStyle(u);
      }
      updateTextStyle();
      const gl = renderer.getContext();
      if (gl && typeof gl.finish === "function") gl.finish();
    }

    window.__hf = window.__hf || {};
    window.__hf.buildReady = window.__hf.buildReady || {};
    window.__hf.buildReady[COMP_ID] = (
      document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve()
    )
      .then(() => loadLexendFont())
      .then((font) => {
        build3DTextMeshes(font);
        return warmGpu();
      });
  </script>
</body>
</html>
EOF

# --- PROJE 2: dualboot_ketra.mp4 (9.49s — Dual Boot TCL Menüsü -> Optik Üstel Zoom + Konik Halka 3D) ---
cat <<'EOF' > "$KETRA_DIR/index.html"
<!doctype html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=240, height=240" />
  <title>KetraWOS 1 — dualboot_ketra (240x240)</title>
  <script src="assets/js/gsap.min.js"></script>
  <script type="importmap">
    {
      "imports": {
        "three": "./assets/three/build/three.module.js",
        "three/addons/": "./assets/three/examples/jsm/"
      }
    }
  </script>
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
    .clip { position: absolute; inset: 0; width: 240px; height: 240px; }
    #scene-3d { position: relative; width: 240px; height: 240px; background: #000000; }
    #gl-3d { position: absolute; inset: 0; width: 100%; height: 100%; pointer-events: none; z-index: 1; filter: blur(0px); }
    #logo-wrap, #logo-front-wrap { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; transform-origin: 120px 114px; }
    #logo-wrap { z-index: 2; }
    #logo-front-wrap { z-index: 4; }
    #logo-svg, #logo-front-svg { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #ketra-menu-row { position: absolute; top: 76px; left: 104px; height: 20px; display: flex; align-items: center; gap: 5px; pointer-events: none; z-index: 6; filter: blur(0px); }
    #ketra-menu-word { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #ketra-menu-ver { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #row-tcl { position: absolute; top: 138px; left: 0; width: 240px; height: 20px; display: flex; align-items: center; justify-content: center; gap: 8px; pointer-events: none; z-index: 6; transform-origin: center center; filter: blur(0px); }
    #tcl-label { width: 82px; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #e5e7eb; white-space: nowrap; }
  </style>
</head>
<body>
  <div id="root" data-composition-id="dualboot_ketra" data-start="0" data-duration="9.49" data-width="240" data-height="240">
    <section id="dualboot-clip" class="clip" data-start="0" data-duration="9.49" data-track-index="1">
      <div id="scene-3d">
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
          </svg>
        </div>

        <div id="logo-front-wrap">
          <svg id="logo-front-svg" viewBox="0 0 240 240" width="240" height="240">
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

  <script type="module">
    import * as THREE from "three";
    import { TTFLoader } from "three/addons/loaders/TTFLoader.js";
    import { Font, FontLoader } from "three/addons/loaders/FontLoader.js";
    import { TextGeometry } from "three/addons/geometries/TextGeometry.js";

    const COMP_ID = "dualboot_ketra";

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

    // Sabitlenmiş 3D Alt Yay (Konik Halka)
    const CFG = {
      mode: "orbit3d",
      startY: 114,
      startZ: -48,
      endZ: 16,
      rx0: -92,
      ry0: 0,
      rz0: 0,
      perspD: 195,
      sc0: 1.00,
      inStart: 0.80,
      inDur: 1.95,
      blur0: 0,
      ls0: -0.01,
      depth3d: 0.0,
      ease: "power1.inOut",
      rxRing: 96,
      rzRing: 86,
      dropY: 23,
      ringY: 150,
      coneTiltDeg: -20,
      arcSpanDeg: 68,
      centerFlat: 0,
      centerTight: 0,
      slowK: 0.14,
      textScale: 0.91,
      charSpread: -0.24,
      textDur: 6.05,
      textDepth3d: 1.4,
      emissiveInt: 0.85,
      fadeWin: 1,
      backBlur: 5.8,
      textColor: "#ffffff",
      sideColor: "#616161",
      crystalLayer: "auto"
    };

    const scene3d = document.getElementById("scene-3d");
    const logoWrap = document.getElementById("logo-wrap");
    const logoFrontWrap = document.getElementById("logo-front-wrap");
    const glCanvas = document.createElement("canvas");
    glCanvas.id = "gl-3d";
    scene3d.prepend(glCanvas);

    const renderer = new THREE.WebGLRenderer({
      canvas: glCanvas,
      alpha: true,
      antialias: true,
      preserveDrawingBuffer: true,
      powerPreference: "high-performance"
    });
    renderer.setClearColor(0x000000, 0);
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.18;
    renderer.setPixelRatio(Math.max(2, Math.min(window.devicePixelRatio || 1, 2)));
    renderer.setSize(240, 240, false);

    const scene = new THREE.Scene();
    const camera = new THREE.PerspectiveCamera(45, 1, 1, 2000);
    camera.fov = (2 * Math.atan(120 / CFG.perspD) * 180) / Math.PI;
    camera.position.set(0, 0, CFG.perspD);
    camera.setViewOffset(240, 240, 0, 6, 240, 240);
    camera.updateProjectionMatrix();

    scene.add(new THREE.AmbientLight(0xdce6f5, 0.75));
    const keyLight = new THREE.DirectionalLight(0xffffff, 2.75);
    keyLight.position.set(-48, 88, 115);
    scene.add(keyLight);

    const fillLight = new THREE.DirectionalLight(0x9ec5ff, 1.05);
    fillLight.position.set(65, 25, 70);
    scene.add(fillLight);

    const rimLight = new THREE.DirectionalLight(0xff80b0, 0.90);
    rimLight.position.set(55, -55, 28);
    scene.add(rimLight);

    const frontMat = new THREE.MeshPhysicalMaterial({
      color: 0xffffff,
      emissive: 0xffffff,
      emissiveIntensity: 0.85,
      roughness: 0.18,
      metalness: 0.04,
      side: THREE.DoubleSide
    });
    const sideMat = new THREE.MeshStandardMaterial({
      color: 0x616161,
      emissive: 0x616161,
      emissiveIntensity: 0.42,
      roughness: 0.20,
      metalness: 0.42,
      side: THREE.DoubleSide
    });

    const textGroup = new THREE.Group();
    const fitGroup = new THREE.Group();
    textGroup.add(fitGroup);
    scene.add(textGroup);

    const charEntries = [];
    let threeReady = false;
    let baseTextWidth = 86;

    async function loadLexendFont() {
      const ttfLoader = new TTFLoader();
      try {
        const data = await ttfLoader.loadAsync("./assets/fonts/Lexend-Bold.ttf");
        return new Font(data);
      } catch (_) {
        const fl = new FontLoader();
        return await fl.loadAsync("./assets/three/examples/fonts/helvetiker_bold.typeface.json");
      }
    }

    function build3DTextMeshes(font) {
      const BUILD_SIZE = 10.0;
      const scaleFactor = BUILD_SIZE / font.data.resolution;
      const chars = "KetraWOS 1".split("");
      let cursorX = 0;

      const temp = [];
      let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;

      for (const ch of chars) {
        if (ch === " ") {
          const sp = ((font.data.glyphs[" "] && font.data.glyphs[" "].ha) || 300) * scaleFactor;
          cursorX += sp + 1.35;
          continue;
        }
        const geo = new TextGeometry(ch, {
          font: font,
          size: BUILD_SIZE,
          depth: 1.0,
          curveSegments: 14,
          bevelEnabled: true,
          bevelThickness: 0.14,
          bevelSize: 0.02,
          bevelSegments: 4
        });
        geo.translate(0, 0, -0.57);
        geo.computeBoundingBox();
        const bb = geo.boundingBox;

        const mFront = frontMat.clone();
        const mSide  = sideMat.clone();
        const mesh = new THREE.Mesh(geo, [mFront, mSide]);
        mesh.position.x = cursorX;
        fitGroup.add(mesh);

        minX = Math.min(minX, cursorX + bb.min.x);
        maxX = Math.max(maxX, cursorX + bb.max.x);
        minY = Math.min(minY, bb.min.y);
        maxY = Math.max(maxY, bb.max.y);

        temp.push({ mesh, mFront, mSide, rawX: cursorX });
        const adv = ((font.data.glyphs[ch] && font.data.glyphs[ch].ha) || 600) * scaleFactor;
        cursorX += adv;
      }

      baseTextWidth = Math.max(1, maxX - minX);
      const cx = (minX + maxX) / 2;
      const cy = (minY + maxY) / 2;

      temp.forEach((item, idx) => {
        item.baseX = item.rawX - cx;
        item.baseY = -cy;
        item.index = idx;
        item.mesh.position.set(item.baseX, item.baseY, 0);
        charEntries.push(item);
      });

      threeReady = true;
      updateTextStyle();
    }

    const introAnim = { uPos: 0, uScale: 0 };
    const textAnim  = { uIn: 0, uOut: 0 };

    function applyLogoIntro() {
      const x = -45 * (1 - introAnim.uPos);
      const y = -25 * (1 - introAnim.uPos);
      const sc = 0.29 * Math.pow(1 / 0.29, introAnim.uScale);
      const tf = `translate(${x.toFixed(3)}px, ${y.toFixed(3)}px) scale(${sc.toFixed(5)})`;
      logoWrap.style.transform = tf;
      logoFrontWrap.style.transform = tf;
    }

    function updateTextStyle(uOverride = null) {
      if (!threeReady) return;

      const u = uOverride !== null ? uOverride : Math.max(0, Math.min(1, textAnim.uIn - textAnim.uOut));
      const D = CFG.perspD;
      const invP = (D - CFG.endZ) / D;
      const normScale = (88.0 * invP) / baseTextWidth;
      fitGroup.scale.set(normScale, normScale, 1);

      const n = charEntries.length;
      const mid = (n - 1) / 2;

      const zDepthScale = Math.max(0.001, CFG.textDepth3d);
      const isFlat = CFG.textDepth3d <= 0.02;
      charEntries.forEach((c) => {
        c.mesh.scale.set(1, 1, zDepthScale);
        c.mFront.color.set(CFG.textColor);
        c.mFront.emissive.set(CFG.textColor);
        c.mFront.emissiveIntensity = isFlat ? 1.0 : CFG.emissiveInt;
        if (c.mSide) {
          c.mSide.color.set(isFlat ? CFG.textColor : CFG.sideColor);
          c.mSide.emissive.set(isFlat ? CFG.textColor : CFG.sideColor);
          c.mSide.emissiveIntensity = isFlat ? 1.0 : 0.65;
        }
        c.mesh.visible = true;
      });

      const R = CFG.rxRing;
      const Rz = R * (CFG.rzRing / 100.0);
      const rxLocal = R / normScale;
      const rzLocal = Rz / normScale;
      const ringTiltRad = THREE.MathUtils.degToRad(CFG.dropY);

      const d = 2.0 * u - 1.0;
      const k = CFG.slowK;
      const p = 0.5 + 0.5 * (k * d + (1.0 - k) * d * d * d);
      const orbit = -Math.PI + 2.0 * Math.PI * p;

      const centerFactor = Math.exp(-Math.pow(orbit / 0.65, 2));
      const baseArc = THREE.MathUtils.degToRad(CFG.arcSpanDeg);
      const arcSpan = baseArc * (1.0 - (CFG.centerTight / 100.0) * centerFactor);
      const baseTilt = THREE.MathUtils.degToRad(CFG.coneTiltDeg);
      const coneTilt = baseTilt * (1.0 - (CFG.centerFlat / 100.0) * centerFactor);
      const rotScale = 1.0 - 0.50 * (CFG.centerFlat / 100.0) * centerFactor;

      const yc = CFG.ringY - 2.0 * centerFactor;
      const xc = 0;
      const zc = 0;
      const rx = -CFG.dropY;
      const sc = CFG.textScale;

      const zDepthCheck = Rz * Math.cos(orbit) * Math.cos(ringTiltRad);

      const fw = Math.max(0.01, CFG.fadeWin / 100.0);
      const opIn = Math.max(0, Math.min(1, u / fw));
      const opOut = Math.max(0, Math.min(1, (1.0 - u) / fw));
      const opRaw = u <= 0.001 || u >= 0.999 ? 0 : Math.min(opIn, opOut);
      const op = opRaw * opRaw * (3 - 2 * opRaw);

      charEntries.forEach((c, i) => {
        const frac = n > 1 ? (c.baseX / (baseTextWidth * 0.5)) : 0;
        const extra = (i - mid) * CFG.charSpread * 0.08;
        const angle = orbit + frac * (arcSpan * 0.5) + extra;

        const px = rxLocal * Math.sin(angle);
        const pz = rzLocal * Math.cos(angle);
        const py = c.baseY;

        c.mesh.position.set(px, py, pz);
        c.mesh.rotation.set(coneTilt, angle * rotScale, 0, "YXZ");
      });

      const tr = op < 0.995;
      charEntries.forEach((c) => {
        c.mFront.transparent = tr; c.mFront.depthWrite = !tr; c.mFront.opacity = op;
        if (c.mSide) { c.mSide.transparent = tr; c.mSide.depthWrite = !tr; c.mSide.opacity = op; }
      });

      let blurPx = 0;
      if (CFG.backBlur > 0 && zDepthCheck < 0) {
        const backFrac = Math.min(1, -zDepthCheck / Math.max(1, CFG.rxRing * 0.85));
        blurPx += backFrac * CFG.backBlur;
      }
      glCanvas.style.filter = blurPx > 0.05 ? `blur(${blurPx.toFixed(2)}px)` : "blur(0px)";

      textGroup.visible = op > 0.005;
      textGroup.position.set(xc, -(yc - 114), zc);
      textGroup.rotation.set(THREE.MathUtils.degToRad(-rx), 0, 0, "XYZ");
      textGroup.scale.set(sc, sc, sc);

      if (zDepthCheck < 0) {
        glCanvas.style.zIndex = "1";
      } else if (u > 0.55 || textAnim.uOut > 0) {
        glCanvas.style.zIndex = "3";
      } else {
        glCanvas.style.zIndex = "5";
      }
      renderer.render(scene, camera);
    }

    function updateFrame() {
      applyLogoIntro();
      updateTextStyle();
    }

    gsap.set(["#hand-lb-group", "#hand-rb-group", "#hand-top-group"], { rotation: 0, svgOrigin: "120 114" });
    applyLogoIntro();

    const tl = gsap.timeline({ paused: true, onUpdate: updateFrame });

    // Seçilmeyen TCL satırı ve küçük menü yazısı sine.inOut ile ipeksi biçimde kaybolur
    tl.fromTo("#ketra-menu-row",
      { opacity: 1, x: 0, y: 0, scale: 1, filter: "blur(0px)" },
      { opacity: 0, x: 10, y: -4, scale: 0.92, filter: "blur(1.5px)", duration: 0.34, ease: "sine.inOut", force3D: false },
      0.12
    );
    tl.fromTo("#row-tcl",
      { opacity: 1, y: 0, scale: 1, filter: "blur(0px)" },
      { opacity: 0, y: 16, scale: 0.82, filter: "blur(2.5px)", duration: 0.40, ease: "sine.inOut", force3D: false },
      0.12
    );

    // Ana KetraWOS logosu (arka + ön katman birlikte) optik üstel büyüme + sine.inOut ile sarsıntısız merkeze gelir
    tl.fromTo(introAnim, { uPos: 0 },   { uPos: 1,   duration: 0.94, ease: "sine.inOut" }, 0.22);
    tl.fromTo(introAnim, { uScale: 0 }, { uScale: 1, duration: 1.08, ease: "sine.inOut" }, 0.22);

    const T = 1.24;
    const MORPH_IN = 2.73;

    tl.fromTo("#top-dark",  { attr: { d: SHAPES.topDarkOrig } },  { attr: { d: SHAPES.topDarkHand },  duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#top-light", { attr: { d: SHAPES.topLightOrig } }, { attr: { d: SHAPES.topLightHand }, duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#lb-dark",   { attr: { d: SHAPES.lbDarkOrig } },   { attr: { d: SHAPES.lbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#lb-light",  { attr: { d: SHAPES.lbLightOrig } },  { attr: { d: SHAPES.lbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#rb-dark",   { attr: { d: SHAPES.rbDarkOrig } },   { attr: { d: SHAPES.rbDarkHand },   duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#rb-light",  { attr: { d: SHAPES.rbLightOrig } },  { attr: { d: SHAPES.rbLightHand },  duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#center-dot-outer", { attr: { r: 34.6 } }, { attr: { r: 17.42 }, duration: MORPH_IN, ease: "sine.inOut" }, T + 0);
    tl.fromTo("#center-dot-inner", { attr: { r: 28.4 } }, { attr: { r: 14.18 }, duration: MORPH_IN, ease: "sine.inOut" }, T + 0);

    tl.fromTo(textAnim, { uIn: 0 }, { uIn: 1, duration: CFG.textDur, ease: "none" }, T + CFG.inStart);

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

    tl.fromTo("#top-dark",  { attr: { d: SHAPES.topDarkHand } },  { attr: { d: SHAPES.topDarkOrig },  duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#top-light", { attr: { d: SHAPES.topLightHand } }, { attr: { d: SHAPES.topLightOrig }, duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#lb-dark",   { attr: { d: SHAPES.lbDarkHand } },   { attr: { d: SHAPES.lbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#lb-light",  { attr: { d: SHAPES.lbLightHand } },  { attr: { d: SHAPES.lbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#rb-dark",   { attr: { d: SHAPES.rbDarkHand } },   { attr: { d: SHAPES.rbDarkOrig },   duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#rb-light",  { attr: { d: SHAPES.rbLightHand } },  { attr: { d: SHAPES.rbLightOrig },  duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#center-dot-outer", { attr: { r: 17.42 } }, { attr: { r: 34.6 }, duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.fromTo("#center-dot-inner", { attr: { r: 14.18 } }, { attr: { r: 28.4 }, duration: MORPH_OUT, ease: "sine.inOut", immediateRender: false }, revShapeStart);
    tl.to({}, { duration: 0.17 }, revShapeStart + MORPH_OUT);

    window.addEventListener("hf-seek", (event) => {
      const d = event && event.detail;
      if (d && typeof d.time === "number") {
        tl.totalTime(Math.min(d.time, tl.totalDuration()), true);
      }
      updateFrame();
    });

    window.__timelines = window.__timelines || {};
    window.__timelines[COMP_ID] = tl;

    async function warmGpu() {
      if (typeof renderer.compileAsync === "function") {
        try { await renderer.compileAsync(scene, camera); } catch (_) {}
      }
      for (const u of [0.15, 0.50, 0.70, 0.90]) {
        updateTextStyle(u);
      }
      updateFrame();
      const gl = renderer.getContext();
      if (gl && typeof gl.finish === "function") gl.finish();
    }

    window.__hf = window.__hf || {};
    window.__hf.buildReady = window.__hf.buildReady || {};
    window.__hf.buildReady[COMP_ID] = (
      document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve()
    )
      .then(() => loadLexendFont())
      .then((font) => {
        build3DTextMeshes(font);
        return warmGpu();
      });
  </script>
</body>
</html>
EOF

# --- PROJE 3: tostock.mp4 (1.88s — Optik Üstel Zoom + Sine.inOut + Saf Vektör Render) ---
cat <<'EOF' > "$TCL_DIR/index.html"
<!doctype html>
<html lang="tr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=240, height=240" />
  <title>KetraWOS — tostock (240x240)</title>
  <script src="assets/js/gsap.min.js"></script>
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
    #logo-wrap { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; transform-origin: 120px 114px; filter: blur(0px); }
    #logo-svg { position: absolute; inset: 0; width: 240px; height: 240px; pointer-events: none; }
    #ketra-menu-row { position: absolute; top: 76px; left: 104px; height: 20px; display: flex; align-items: center; gap: 5px; pointer-events: none; filter: blur(0px); }
    #ketra-menu-word { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #ketra-menu-ver { font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #ffffff; }
    #tcl-logo-wrap { position: absolute; top: 99.5px; left: 54px; width: 132px; height: 41px; pointer-events: none; transform-origin: center center; }
    #tcl-logo-svg { display: block; width: 132px; height: 41px; }
    #tcl-label { position: absolute; top: 138px; left: 105px; width: 82px; height: 20px; display: flex; align-items: center; font-family: "Lexend", sans-serif; font-weight: 700; font-size: 12px; line-height: 1; color: #e5e7eb; white-space: nowrap; pointer-events: none; filter: blur(0px); }
  </style>
</head>
<body>
  <div id="root" data-composition-id="tostock" data-start="0" data-duration="1.88" data-width="240" data-height="240">
    <section id="tclboot-clip" class="clip" data-start="0" data-duration="1.88" data-track-index="1">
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
    const tclWrap = document.getElementById("tcl-logo-wrap");
    const introAnim = { uPos: 0, uScale: 0 };

    function applyTclIntro() {
      const x = -45 * (1 - introAnim.uPos);
      const y = 28 * (1 - introAnim.uPos);
      const sc = 0.333 * Math.pow(1 / 0.333, introAnim.uScale);
      tclWrap.style.transform = `translate(${x.toFixed(3)}px, ${y.toFixed(3)}px) scale(${sc.toFixed(5)})`;
    }

    gsap.set("#logo-wrap", { x: -45, y: -25, scale: 0.29, transformOrigin: "120px 114px", force3D: false });
    applyTclIntro();

    const tl = gsap.timeline({ paused: true, onUpdate: applyTclIntro });

    // Seçilmeyen KetraWOS logosu ve menü yazıları sine.inOut ile ipeksi biçimde kaybolur
    tl.fromTo("#logo-wrap",
      { opacity: 1, x: -45, y: -25, scale: 0.29, filter: "blur(0px)" },
      { opacity: 0, x: -48, y: -36, scale: 0.20, filter: "blur(2.5px)", duration: 0.38, ease: "sine.inOut", force3D: false },
      0.12
    );
    tl.fromTo("#ketra-menu-row",
      { opacity: 1, x: 0, y: 0, scale: 1, filter: "blur(0px)" },
      { opacity: 0, x: 8, y: -8, scale: 0.90, filter: "blur(1.5px)", duration: 0.34, ease: "sine.inOut", force3D: false },
      0.12
    );
    tl.fromTo("#tcl-label",
      { opacity: 1, x: 0, scale: 1, filter: "blur(0px)" },
      { opacity: 0, x: 14, scale: 0.92, filter: "blur(1.5px)", duration: 0.30, ease: "sine.inOut", force3D: false },
      0.12
    );

    // Ana TCL logosu optik üstel büyüme + sine.inOut ile sarsıntısız merkeze oturur
    tl.fromTo(introAnim, { uPos: 0 },   { uPos: 1,   duration: 0.83, ease: "sine.inOut" }, 0.24);
    tl.fromTo(introAnim, { uScale: 0 }, { uScale: 1, duration: 0.97, ease: "sine.inOut" }, 0.24);
    tl.to({}, { duration: 0.67 }, 1.21);

    window.addEventListener("hf-seek", (event) => {
      const d = event && event.detail;
      if (d && typeof d.time === "number") {
        tl.totalTime(Math.min(d.time, tl.totalDuration()), true);
      }
      applyTclIntro();
    });

    window.__timelines = window.__timelines || {};
    window.__timelines["tostock"] = tl;

    window.__hf = window.__hf || {};
    window.__hf.buildReady = window.__hf.buildReady || {};
    window.__hf.buildReady["tostock"] =
      document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve();
  </script>
</body>
</html>
EOF

# 5. HTML Güvenlik Politikası + HyperFrames Lint & Check
log "5/6 — HTML güvenlik politikası, lint ve check doğrulaması yapılıyor..."
node -e '
  const fs = require("fs");
  const allowed = new Set([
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
ok "HTML dış kaynak politikası doğrulandı (tüm varlıklar yerel)."

"$HF_BIN" lint "$MORPH_DIR"
"$HF_BIN" check "$MORPH_DIR"
"$HF_BIN" lint "$KETRA_DIR"
"$HF_BIN" check "$KETRA_DIR"
"$HF_BIN" lint "$TCL_DIR"
"$HF_BIN" check "$TCL_DIR"
ok "Tüm 3 proje lint ve check kontrolünden geçti."

# 6. Tüm 3 Videoyu Render Etme (60fps)
log "6/6 — Tüm 3 video (240x240, 60fps) render ediliyor..."
"$HF_BIN" render "$MORPH_DIR" --fps 60 --output "$OUT_DIR/boot.mp4"
"$HF_BIN" render "$KETRA_DIR" --fps 60 --output "$OUT_DIR/dualboot_ketra.mp4"
"$HF_BIN" render "$TCL_DIR"   --fps 60 --output "$OUT_DIR/tostock.mp4"

log "TAMAMLANDI! Tüm 3 video başarıyla oluşturuldu:"
ls -lh \
  "$OUT_DIR/boot.mp4" \
  "$OUT_DIR/dualboot_ketra.mp4" \
  "$OUT_DIR/tostock.mp4"
