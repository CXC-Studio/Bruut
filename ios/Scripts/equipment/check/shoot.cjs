// Screenshots contact.html with the exported kit.
//   node shoot.cjs <Equipment.xcassets> <geometry.json> <out.png> [--debug | --gold]
// Needs Playwright with Chromium (require('playwright')).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

(async () => {
  const [cat, geoPath, out, flag] = process.argv.slice(2);
  const geo = fs.readFileSync(geoPath, 'utf8');
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: 3, viewport: { width: 900, height: 1200 } });
  await page.addInitScript({ content: `window.GEO = ${geo}; window.CAT = ${JSON.stringify('file://' + path.resolve(cat))};` });
  const url = 'file://' + path.resolve(__dirname, 'contact.html') + (flag === '--debug' ? '?debug=1' : flag === '--gold' ? '?gold=1' : '');
  await page.goto(url);
  await page.waitForLoadState('networkidle');
  await page.evaluate(() => Promise.all([...document.images].map(i => i.complete ? 0 : new Promise(r => { i.onload = i.onerror = r; }))));
  const broken = await page.evaluate(() => [...document.images].filter(i => !i.naturalWidth).map(i => i.src));
  if (broken.length) console.error('missing images:', broken);
  await page.locator('#sheet').screenshot({ path: out });
  await browser.close();
})();
