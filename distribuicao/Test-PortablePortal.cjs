'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { chromium } = require('playwright');

async function checkPortal(root) {
  const options = process.env.BC_CHROMIUM
    ? { executablePath: process.env.BC_CHROMIUM }
    : { channel: 'msedge' };
  const browser = await chromium.launch(options);
  try {
    const page = await browser.newPage();
    const failures = [];
    page.on('pageerror', error => failures.push(error.message));
    page.on('requestfailed', request => failures.push(request.url()));
    await page.route('http**', request => request.abort());
    await page.goto(pathToFileURL(path.join(root, 'index.html')).href);
    assert.equal(await page.locator('.brand a').textContent(), 'Central BC · v0.0.1');
    const links = await page.locator('#nav a').evaluateAll(nodes => nodes.map(node => node.href));
    assert.equal(links.length, 9);
    for (const link of links) {
      assert.equal(new URL(link).protocol, 'file:');
      await page.goto(link);
      assert.equal(await page.locator('.brand a').textContent(), 'Central BC · v0.0.1');
    }
    assert.deepEqual(failures, []);
    console.log('PASS portal offline, version and catalog links');
  } finally {
    await browser.close();
  }
}

checkPortal(process.argv[2]).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
