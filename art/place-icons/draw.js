// Draws place-icons.png (512 x 512, four 128-pixel icons across) from
// icons.js: node draw.js, with Playwright installed. Upload the picture to
// Roblox and put its id in src/shared/World/PlaceMarks.luau.
const { chromium } = require('playwright');
const icons = require('./icons.js');

const cell = ([name, shapes], i) => `
<svg x="${(i % 4) * 128}" y="${Math.floor(i / 4) * 128}" width="128" height="128" viewBox="-14 -14 156 156">
  <mask id="m${name}" maskUnits="userSpaceOnUse" x="-14" y="-14" width="156" height="156">${shapes}</mask>
  <rect x="-14" y="-14" width="156" height="156" fill="#fff" mask="url(#m${name})"/>
</svg>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 512, height: 512 } });
  await page.setContent(`<style>body{margin:0}</style>
    <svg xmlns="http://www.w3.org/2000/svg" width="512" height="512">${icons.map(cell).join('')}</svg>`);
  await page.screenshot({ path: 'place-icons.png', omitBackground: true });
  await browser.close();
})();
