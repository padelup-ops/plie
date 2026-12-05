#!/usr/bin/env node
// Draws Repline's icons and launch screens into app/art, from the mark in this file (the same
// shapes as app/src/components/BrandLogo.jsx). Needs Playwright's Chromium and Python's Pillow
// (the App Store refuses an icon with an alpha channel, so the PNGs are flattened to RGB).
//
//   node tools/icon.mjs
import { createRequire } from 'node:module'
import { execFileSync } from 'node:child_process'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const { chromium } = createRequire(import.meta.url)('playwright')
const OUT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../app/art')
const BRAND = '#ff6a1a'
const mark = (x, y, size, color = BRAND) => `<g transform="translate(${x} ${y}) scale(${size / 100})" fill="${color}" stroke="${color}">
  <polyline points="12,74 36,48 54,62 76,34" fill="none" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="86" cy="20" r="9" stroke="none"/></g>`

const icon = n => `<svg xmlns="http://www.w3.org/2000/svg" width="${n}" height="${n}" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1b1e27"/><stop offset="1" stop-color="#090a0e"/></linearGradient>
    <radialGradient id="glow" cx="0.72" cy="0.26" r="0.7"><stop offset="0" stop-color="${BRAND}" stop-opacity="0.34"/><stop offset="1" stop-color="${BRAND}" stop-opacity="0"/></radialGradient>
    <linearGradient id="ink" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="#ff8a3d"/><stop offset="1" stop-color="#ff4d1a"/></linearGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg)"/>
  <rect width="1024" height="1024" fill="url(#glow)"/>
  <g transform="translate(182 196) scale(6.6)" fill="url(#ink)" stroke="url(#ink)">
    <polyline points="12,74 36,48 54,62 76,34" fill="none" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
    <circle cx="86" cy="20" r="9" stroke="none"/></g>
</svg>`

const splash = dark => `<svg xmlns="http://www.w3.org/2000/svg" width="2732" height="2732" viewBox="0 0 2732 2732">
  <rect width="2732" height="2732" fill="${dark ? '#0c0e12' : '#f4f5f8'}"/>
  ${mark(1366 - 150, 1366 - 150, 300)}
</svg>`

const browser = await chromium.launch()
const page = await browser.newPage({ deviceScaleFactor: 1 })
async function draw(svg, size, name) {
  await page.setViewportSize({ width: size, height: size })
  await page.setContent(`<body style="margin:0">${svg}</body>`)
  const file = path.join(OUT, name)
  await page.screenshot({ path: file, clip: { x: 0, y: 0, width: size, height: size } })
  execFileSync('python3', ['-I', '-c', 'import sys;from PIL import Image;p=sys.argv[1];Image.open(p).convert("RGB").save(p,optimize=True)', file])
  console.log(name)
}
await draw(icon(1024), 1024, 'AppIcon-1024.png')
await draw(icon(512), 512, 'icon-512.png')
await draw(icon(180), 180, 'icon-180.png')
await draw(splash(true), 2732, 'splash-dark.png')
await draw(splash(false), 2732, 'splash-light.png')
await browser.close()
