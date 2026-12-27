// npm install --no-save --package-lock=false playwright && npx playwright install webkit
// node scripts/macos-proxy/test-palette.mjs
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import { test } from "node:test";

const { webkit, chromium } = createRequire(import.meta.url)("playwright");
const engine = process.env.CHROMIUM ? chromium : webkit;
const tabs = [
  ["Tokyo – Google Maps", "https://www.google.com/maps", "Tokyo", 0],
  ["Tokyo en 5 jours", "https://notion.so/notes", "Tokyo", 0],
  ["Vols Séoul → Tokyo", "https://www.google.com/travel", "Corée", 1],
  ["Tokyo de nuit en 4K", "https://youtube.com/watch?v=12", "Tokyo", 0],
  ["Logements à Séoul", "https://airbnb.fr/", "Corée", 1],
  ["Mexico – Google Maps", "https://google.com/maps", "Mexique", 2],
  ["Mexico City Radio", "https://open.spotify.com/", "Mexique", 2],
  [
    '<img src=x onerror="alert(1)">',
    "https://name:secret@example.net/path?token=hidden#test",
    "Mexique",
    2,
  ],
].map(([title, url, space, group], key) => ({
  title,
  url,
  space,
  group,
  key,
}));

test("the palette sends only explicit choices to the macOS host", async (t) => {
  const browser = await engine.launch({
    executablePath: process.env.CHROMIUM || process.env.WEBKIT,
  });
  t.after(() => browser.close());
  const page = await browser.newPage({ viewport: { width: 720, height: 650 } });
  page.setDefaultTimeout(3000);
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.route("**/*", (route) => {
    const url = new URL(route.request().url());
    const files = ["/index.html", "/palette.js", "/palette.css"];
    if (url.origin === "https://palette.test" && files.includes(url.pathname)) {
      const file = new URL("./palette" + url.pathname, import.meta.url);
      return route.fulfill({ path: fileURLToPath(file) });
    }
    errors.push(url.href);
    return route.abort();
  });
  await page.addInitScript(() => {
    window.messages = [];
    window.webkit = {
      messageHandlers: {
        palette: {
          postMessage(message) {
            if (message.action !== "resize") window.messages.push(message);
          },
        },
      },
    };
  });
  await page.goto("https://palette.test/index.html");
  const open = async (prefs = {}) =>
    page.evaluate(
      (state) => {
        window.palette.open(state);
        window.messages = [];
      },
      { tabs, canCapture: true, ...prefs },
    );
  const messages = () => page.evaluate(() => window.messages);
  const query = page.locator("#query");
  const results = page.locator("#tabs button");
  const selected = page.locator('[aria-selected="true"]');
  await open();
  assert.equal(await page.locator("aside").isVisible(), false);
  assert.equal(await page.isChecked('[value="compact"]'), true);
  assert.equal(await page.locator("main.preview").count(), 0);
  assert.equal(await results.count(), 8);
  assert.equal(await page.locator("#tabs img").count(), 0);
  assert.equal(
    await query.evaluate((el) => document.activeElement === el),
    true,
  );
  await query.fill("coree SEOUL");
  assert.equal(await results.count(), 2);
  await query.press("ArrowDown");
  assert.match(await selected.innerText(), /Logements/);
  assert.deepEqual(await messages(), []);
  await query.press("Enter");
  await query.press("Enter");
  assert.deepEqual(await messages(), [{ action: "activate", key: 4 }]);

  await open();
  await query.fill("maps");
  assert.equal(await results.count(), 2);
  await query.press("ArrowUp");
  assert.match(await selected.innerText(), /Rechercher/);
  await query.press("Escape");
  assert.deepEqual(await messages(), [{ action: "cancel" }]);

  await open();
  await query.fill("Tokyo");
  await query.press("Meta+Enter");
  assert.deepEqual(await messages(), [{ action: "search", query: "Tokyo" }]);
  await open();
  await query.fill("   transport & café #1   ");
  assert.equal(await results.count(), 0);
  await query.press("Enter");
  assert.deepEqual(await messages(), [
    { action: "search", query: "transport & café #1" },
  ]);

  await open();
  await query.fill("Tokyo");
  await page.click("#gear");
  await page.check('[value="preview"]');
  assert.equal(await page.locator("aside").isVisible(), true);
  assert.equal(await page.textContent("#address"), "google.com/maps");
  assert.equal(await page.isChecked("#capture"), false);
  await page.check("#capture");
  const prefs = (await messages()).at(-1);
  assert.deepEqual(prefs, { action: "settings", preview: true, capture: true });
  await page.evaluate(() => window.palette.clear());
  await open(prefs);
  assert.equal(await page.isChecked('[value="preview"]'), true);
  await query.fill("example.net");
  assert.equal(await page.textContent("#address"), "example.net/path");
  await page.evaluate(() => {
    const gif = "R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==";
    window.palette.image(7, "data:image/gif;base64," + gif);
  });
  assert.equal(await page.isVisible("#picture img"), true);
  await page.click("#gear");
  await page.check('[value="compact"]');
  assert.deepEqual((await messages()).at(-1), {
    action: "settings",
    preview: false,
    capture: false,
  });
  assert.equal(await page.getAttribute("#picture img", "src"), null);
  await page.click("#clear");
  assert.equal(await results.count(), 8);
  await results.nth(6).click();
  assert.deepEqual((await messages()).at(-1), { action: "activate", key: 6 });
  await page.evaluate(() => window.palette.error("Onglet fermé"));
  assert.equal(await page.textContent("#error"), "Onglet fermé");
  await page.click("#web button");
  assert.deepEqual((await messages()).at(-1), { action: "search", query: "" });
  await open({ preview: true, canCapture: false });
  await page.click("#gear");
  assert.equal(await page.isVisible("#pictures"), false);
  assert.deepEqual(errors, []);
});
