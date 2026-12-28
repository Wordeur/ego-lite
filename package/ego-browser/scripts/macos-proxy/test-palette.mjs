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
  window: "w" + group,
  tab: "t" + key,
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
  assert.equal(await results.count(), 3);
  assert.equal(await page.getAttribute("#current", "aria-pressed"), "true");
  assert.equal(await page.locator("#tabs img").count(), 0);
  assert.equal(
    await query.evaluate((el) => document.activeElement === el),
    true,
  );
  await query.fill("coree SEOUL");
  assert.equal(await results.count(), 0);
  await page.click("#scope");
  assert.equal(await query.inputValue(), "coree SEOUL");
  assert.equal(await results.count(), 2);
  await query.press("ArrowDown");
  assert.match(await selected.innerText(), /Logements/);
  assert.deepEqual(await messages(), []);
  await query.press("Enter");
  await query.press("Enter");
  assert.deepEqual(await messages(), [{ action: "activate", key: 4 }]);

  await open();
  await query.fill("maps");
  assert.equal(await results.count(), 1);
  await page.click("#scope");
  assert.equal(await results.count(), 2);
  await page.click("#current");
  assert.equal(await results.count(), 1);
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
  await page.click("#scope");
  await query.fill("example.net");
  await query.press("ArrowDown");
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
  assert.match(await results.first().innerText(), /Corée/);
  assert.match(await results.nth(1).innerText(), /Corée/);
  await results.filter({ hasText: "Mexico City Radio" }).click();
  assert.deepEqual((await messages()).at(-1), { action: "activate", key: 6 });
  await page.evaluate(() => window.palette.error("Onglet fermé"));
  assert.equal(await page.textContent("#error"), "Onglet fermé");
  await page.click("#web button");
  assert.deepEqual((await messages()).at(-1), { action: "search", query: "" });
  for (const [input, url] of [
    ["youtube.com", "https://youtube.com/"],
    ["open.spotify.com/track/1", "https://open.spotify.com/track/1"],
    ["https://EXAMPLE.org:8080/a?b=1#c", "https://example.org:8080/a?b=1#c"],
    ["http://localhost:3000", "http://localhost:3000/"],
    ["127.0.0.1:8000", "http://127.0.0.1:8000/"],
    ["[::1]:8000", "http://[::1]:8000/"],
    ["bücher.de", "https://xn--bcher-kva.de/"],
  ]) {
    await open();
    await query.fill(input);
    assert.match(await selected.innerText(), /Ouvrir/);
    await query.press("Enter");
    assert.deepEqual(await messages(), [{ action: "navigate", url }]);
  }
  for (const input of ["prix 2.5", "2026", "name@example.org", "file:///x"]) {
    await open();
    await query.fill(input);
    await query.press("Enter");
    assert.deepEqual(await messages(), [{ action: "search", query: input }]);
  }

  await open();
  await query.fill("https://name:secret@example.org");
  await query.press("Enter");
  assert.deepEqual(await messages(), []);
  assert.equal(await page.isVisible("#error"), true);

  const closed = page.locator("#closed button");
  await open({ trackable: true });
  const remaining = tabs.filter((tab) => ![1, 4, 7].includes(tab.key));
  await open({ trackable: true, tabs: remaining });
  assert.equal(await closed.count(), 1);
  assert.match(await closed.innerText(), /notion.so\/notes/);
  await page.click("#scope");
  assert.equal(await closed.count(), 2);
  await query.fill("logements");
  assert.equal(await closed.count(), 1);
  await query.press("Enter");
  assert.deepEqual(await messages(), [
    { action: "reopen", window: "w1", url: "https://airbnb.fr/" },
  ]);
  await open({ trackable: false, tabs: remaining });
  await page.click("#scope");
  assert.equal(await closed.count(), 0);
  await open({ trackable: true });
  await page.click("#scope");
  assert.equal(await closed.count(), 0);

  await open({ preview: true, canCapture: false });
  await page.click("#gear");
  assert.equal(await page.isVisible("#pictures"), false);
  assert.equal(await page.isVisible("#visualOption"), false);
  await open();
  await page.click("#gear");
  assert.equal(await page.isChecked("#visual"), false);
  await page.check("#visual");
  assert.deepEqual((await messages()).at(-1), { action: "visual", enabled: true });
  assert.equal(await page.isChecked("#capture"), false);
  await page.evaluate(() => window.palette.visualDenied());
  assert.equal(await page.isChecked("#visual"), false);
  assert.match(await page.innerText("#error"), /Enregistrement/);
  await open({ preview: true, visual: true });
  await page.click("#gear");
  assert.equal(await page.isChecked("#visual"), true);
  await page.uncheck("#visual");
  assert.deepEqual((await messages()).at(-1), {
    action: "visual",
    enabled: false,
  });
  assert.equal(await page.isChecked('[value="preview"]'), true);
  // Three Spaces in the service, just one window exposed by AppleScript.
  const local = tabs.filter((tab) => tab.group === 0);
  const spaces = [
    { id: 1, name: "Tokyo", complete: true, items: local },
    {
      id: 2,
      name: "Corée",
      complete: false,
      items: [{ title: "Café Séoul", url: "" }],
    },
    { id: 3, name: "Mexique", complete: true, items: [tabs[6]] },
  ];
  const entries = page.locator("#spaceRows [role=option]");
  const reply = (request, data) =>
    page.evaluate(
      ([id, result]) => window.palette.spaces(id, result),
      [request, data],
    );
  await open({ tabs: local, canListSpaces: true, trackable: true });
  assert.equal(await page.isVisible("#inventory"), false);
  await page.click("#scope");
  const lookup = (await messages()).at(-1);
  assert.equal(lookup.action, "listSpaces");
  await reply(lookup.request, spaces);
  assert.match(await page.innerText("#inventoryStatus"), /3 Spaces/);
  assert.equal(await entries.count(), 5);
  assert.deepEqual(
    (await entries.locator(".space").allTextContents()).slice(0, 3),
    ["Corée", "Mexique", "Tokyo"],
  );
  assert.equal(await results.count(), local.length);
  await query.fill("coree seoul");
  assert.equal(await entries.count(), 1);
  assert.match(await entries.first().innerText(), /Café Séoul/);
  assert.equal(await results.count(), 0);
  await entries.first().click();
  assert.equal(await entries.first().getAttribute("aria-selected"), "true");
  assert.equal(await page.isVisible("#error"), false);
  assert.deepEqual((await messages()).at(-1), {
    action: "reveal",
    request: lookup.request,
    spaceID: 2,
    item: 0,
  });
  await query.press("Enter");
  assert.equal((await messages()).length, 2);
  // Denial must preserve the selection and release the busy state. A retry
  // never opens Settings or Finder on behalf of the user.
  await page.evaluate(() => window.palette.accessBlocked("accessibility-required"));
  assert.equal(await page.isVisible("#accessHelp"), true);
  assert.match(await page.innerText("#accessStatus"), /non reconnu/);
  assert.equal(await query.inputValue(), "coree seoul");
  assert.equal((await messages()).length, 2);
  await query.press("Enter");
  assert.deepEqual((await messages()).at(-1), (await messages())[1]);
  await page.evaluate(() => window.palette.accessBlocked("event-access-required"));
  assert.match(await page.innerText("#accessStatus"), /clics/);
  assert.equal((await messages()).length, 3);
  await page.click("#openAccessibility");
  await page.click("#showPalette");
  assert.deepEqual((await messages()).slice(-2), [
    { action: "openAccessibility" },
    { action: "showPalette" },
  ]);
  await page.click("#gear");
  await page.evaluate(() =>
    window.palette.error("Actualise la liste des Spaces."),
  );
  await page.evaluate(() => window.palette.error(""));
  await query.fill("spotify");
  assert.equal(await page.isVisible("#error"), false);
  assert.match(await entries.first().innerText(), /Mexico City Radio/);
  await page.click("#current");
  assert.equal(await entries.count(), 0);
  assert.equal(await query.inputValue(), "spotify");
  await page.click("#scope");
  const refresh = (await messages()).at(-1);
  assert.notEqual(refresh.request, lookup.request);
  await reply(lookup.request, spaces);
  assert.equal(await entries.count(), 0);
  await query.fill("coree");
  await reply(refresh.request, spaces);
  assert.match(await entries.first().innerText(), /Corée/);
  await page.click("#scope");
  const pending = (await messages()).at(-1);
  await page.click("#current");
  assert.equal((await messages()).at(-1).action, "cancelSpaces");
  await reply(pending.request, spaces);
  assert.equal(await entries.count(), 0);

  await open({ canListSpaces: false, trackable: false, tabs: local });
  await page.click("#scope");
  assert.deepEqual(await messages(), []);
  assert.equal(await entries.count(), 0);
  await open({ canListSpaces: true });
  await page.click("#scope");
  await query.press("ArrowDown");
  await reply((await messages()).at(-1).request, null);
  assert.match(await page.innerText("#inventoryStatus"), /indisponible/);
  await query.press("Enter");
  assert.deepEqual((await messages()).at(-1), { action: "activate", key: 4 });
  await open({ tabs: tabs.map((tab) => ({ ...tab, space: "Même nom" })) });
  await page.click("#scope");
  assert.equal(await page.locator("#tabs .space-heading").count(), 3);
  assert.equal(await results.count(), tabs.length);
  await results.filter({ hasText: "Mexico City Radio" }).click();
  assert.deepEqual((await messages()).at(-1), { action: "activate", key: 6 });
  assert.equal(await page.locator("button .space-heading").count(), 0);
  assert.equal(await page.locator("#inventoryLabel").count(), 0);
  assert.equal(
    await page.getAttribute("#inventoryStatus", "class"),
    "visually-hidden",
  );
  assert.equal(await page.locator(".space-heading[tabindex]").count(), 0);
  // The keyboard must use the original item index even after filtering and
  // sorting, even if a different profile has an identically titled tab.
  await open({ canListSpaces: true, preview: true });
  await page.click("#scope");
  const latest = (await messages()).at(-1);
  await reply(latest.request, [
    { id: 21, name: "Tokyo", complete: true, items: [tabs[6], tabs[1]] },
    { id: 18, name: "Berlin", complete: true, items: [tabs[1]] },
  ]);
  await query.fill("Tokyo notion");
  assert.equal(await entries.count(), 2);
  await query.press("ArrowDown");
  await query.press("Enter");
  assert.deepEqual((await messages()).at(-1), {
    action: "reveal",
    request: latest.request,
    spaceID: 21,
    item: 1,
  });
  await open({ accessIssue: "accessibility-required" });
  await page.click("#gear");
  assert.equal(await page.isVisible("#accessHelp"), true);
  await open({ accessIssue: "" });
  await page.click("#gear");
  assert.equal(await page.isVisible("#accessHelp"), false);
  assert.match(await page.innerText("#accessStatus"), /autorisé/);
  assert.deepEqual(await messages(), []);
  assert.deepEqual(errors, []);
});
