// Renders SVG files to PNGs of the SVG's own size with Chromium, keeping
// transparency (layers stay transparent; full icons fill every pixel).
//   node svg2png.cjs a.svg [b.svg ...]   -> a.png, b.png beside each SVG
// Needs Playwright with Chromium (require('playwright')).
const { chromium } = require('playwright');
const fs = require('fs');

(async () => {
  const files = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: 1, viewport: { width: 1024, height: 1024 } });
  for (const f of files) {
    const svg = fs.readFileSync(f, 'utf8');
    const w = Number((svg.match(/width="(\d+)"/) || [])[1] || 1024);
    const h = Number((svg.match(/height="(\d+)"/) || [])[1] || 1024);
    await page.setViewportSize({ width: w, height: h });
    await page.setContent(`<!doctype html><html><body style="margin:0;background:transparent">${svg}</body></html>`);
    await page.screenshot({ path: f.replace(/\.svg$/, '.png'), omitBackground: true, clip: { x: 0, y: 0, width: w, height: h } });
  }
  await browser.close();
})();
