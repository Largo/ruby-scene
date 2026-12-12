// Runs site/bench.html (bench.wasm, --bench N --audio) in headless Chromium and prints its output.
import { createRequire } from 'module';
const { chromium } = createRequire(process.env.NODE_PATH ? process.env.NODE_PATH + '/' : import.meta.url)('playwright');
const [url = 'http://127.0.0.1:8099/bench.html', n = '600'] = process.argv.slice(2);
const browser = await chromium.launch();
const page = await browser.newPage();
await page.goto(`${url}?n=${n}`);
await page.waitForFunction(() => window.benchResult, null, { timeout: 120000 });
console.log(await page.evaluate(() => window.benchResult));
console.log('browser ' + browser.version());
await browser.close();
