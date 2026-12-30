// Renders icon.html into every size of AppIcon.appiconset and updates its Contents.json.
const { chromium } = require('playwright');
const path = require('path'); const fs = require('fs');

const ICON_SET = path.join(__dirname, '../../Something/Assets.xcassets/AppIcon.appiconset');
const POINT_SIZES = [16, 32, 128, 256, 512];
const MASTER_PIXELS = 1024;
// Up to this many pixels, the magnifier and the query of the regular drawing turn to mush.
const SMALL_ART_MAXIMUM_PIXELS = 32;

// Halving step by step averages all pixels, where a single big step would skip some.
const downscale = (page, base64, pixels) => page.evaluate(async ([data, target]) => {
  const image = new Image();
  image.src = `data:image/png;base64,${data}`;
  await image.decode();
  let source = image, size = image.width;
  while (size > target) {
    size = Math.max(target, size / 2);
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = size;
    const context = canvas.getContext('2d');
    context.imageSmoothingQuality = 'high';
    context.drawImage(source, 0, 0, size, size);
    source = canvas;
  }
  return source.toDataURL('image/png').split(',')[1];
}, [base64, pixels]);

(async () => {
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage({ viewport: { width: MASTER_PIXELS, height: MASTER_PIXELS } });
  page.on('pageerror', (e) => console.log('pageerror:', e.message));
  await page.goto('http://localhost:8765/icon.html');
  await page.waitForFunction('window.ready === true', null, { timeout: 30000 });

  const masters = {};
  for (const name of ['regular', 'small']) {
    await page.evaluate((n) => window.drawIcon(n), name);
    masters[name] = (await page.screenshot({ omitBackground: true })).toString('base64');
  }

  const images = [];
  for (const points of POINT_SIZES) for (const scale of [1, 2]) {
    const pixels = points * scale;
    const master = masters[pixels <= SMALL_ART_MAXIMUM_PIXELS ? 'small' : 'regular'];
    const data = pixels === MASTER_PIXELS ? master : await downscale(page, master, pixels);
    const filename = `icon_${points}x${points}${scale === 2 ? '@2x' : ''}.png`;
    fs.writeFileSync(path.join(ICON_SET, filename), Buffer.from(data, 'base64'));
    images.push({ filename, idiom: 'mac', scale: `${scale}x`, size: `${points}x${points}` });
  }
  // Xcode writes a space before each colon.
  const contents = JSON.stringify({ images, info: { author: 'xcode', version: 1 } }, null, 2).replace(/": /g, '" : ');
  fs.writeFileSync(path.join(ICON_SET, 'Contents.json'), `${contents}\n`);
  await browser.close();
})();
