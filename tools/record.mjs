// Records the page with Playwright (video, no sound) and notes when the music started,
// so tools/record.sh can lay the soundtrack under it.
// node tools/record.mjs URL OUTDIR SECONDS START_OFFSET
import { createRequire } from 'module';
import fs from 'fs';
const { chromium } = createRequire(process.env.NODE_PATH ? process.env.NODE_PATH + '/' : import.meta.url)('playwright');
const [url, out, secs = '30', start = '0'] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 }, recordVideo: { dir: out, size: { width: 1280, height: 800 } } });
const t0 = Date.now();
const page = await ctx.newPage();
await page.goto(`${url}?start=${start}`);
await page.waitForFunction(() => window.sceneReady);
await page.waitForTimeout(1500);
await page.click('#start');
const clickAt = (Date.now() - t0) / 1000;
const stats = [];
for (let s = 0; s < +secs; s++) {
  await page.waitForTimeout(1000);
  stats.push(await page.evaluate(() => window.stats));
  if (s === 7 || s === 15) await page.keyboard.press('s');
}
const video = page.video();
await ctx.close();
await browser.close();
const path = await video.path();
fs.writeFileSync(`${out}/record.json`, JSON.stringify({ video: path, clickAt, start: +start, secs: +secs, stats }, null, 1));
console.log(JSON.stringify({ video: path, clickAt, fps: stats.map(s => s && Math.round(s.fps)) }));
