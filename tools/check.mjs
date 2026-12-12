// Headless check: load the page, click, let it run, read fps and Ruby ms, save screenshots.
// NODE_PATH=/usr/local/lib/node_modules node tools/check.mjs [url] [outdir] [seconds]
import { createRequire } from 'module';
const { chromium } = createRequire(process.env.NODE_PATH ? process.env.NODE_PATH + '/' : import.meta.url)('playwright');
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const out = process.argv[3] || '/tmp/spinel-promo-ruby-demoscene/shots';
const secs = +(process.argv[4] || 20);
const fs = await import('fs'); fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required', '--enable-gpu-rasterization', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
page.on('console', m => console.log('console:', m.text()));
page.on('pageerror', e => console.log('pageerror:', e.message));
await page.goto(url);
if (process.env.CSS) await page.addStyleTag({ content: process.env.CSS });
await page.waitForFunction(() => window.sceneReady, null, { timeout: 30000 });
await page.screenshot({ path: `${out}/start.png` });
await page.click('#start');
const samples = [];
for (let s = 1; s <= secs; s++) {
  await page.waitForTimeout(1000);
  const st = await page.evaluate(() => window.stats);
  samples.push(st);
  console.log(`t=${s}s`, JSON.stringify(st));
  if (s === 6) await page.screenshot({ path: `${out}/run6.png` });
  if (s === 12) { await page.keyboard.press('s'); }
  if (s === 14) await page.screenshot({ path: `${out}/split14.png` });
  if (s === 18) await page.keyboard.press('s');
}
await page.screenshot({ path: `${out}/end.png` });
await browser.close();
