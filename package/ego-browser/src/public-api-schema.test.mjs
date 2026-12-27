import test from "node:test";
import assert from "node:assert/strict";

import {
  PUBLIC_API_SCHEMA,
  validatePublicApiOptions,
} from "../dist/src/public-api-schema.js";

test("the public API schema contains the v2 entry points and object methods", () => {
  const names = new Set(PUBLIC_API_SCHEMA.map((entry) => entry.name));
  for (const name of [
    "profiles",
    "listTaskSpaces",
    "createTaskSpace",
    "useTaskSpace",
    "taskSpace",
    "claimTaskSpace",
    "takeOverTaskSpace",
    "TaskSpace.spaceId",
    "TaskSpace.userPage",
    "TaskSpace.pages",
    "TaskSpace.tabs",
    "TaskSpace.newPage",
    "TaskSpace.finish",
    "Page.snapshot",
    "Page.reload",
    "Page.targetId",
    "Page.waitForEvent",
    "Download.page",
    "Download.url",
    "Download.suggestedFilename",
    "Download.saveAs",
    "Download.path",
    "Download.failure",
    "Download.cancel",
    "Download.delete",
    "Page.waitForURL",
    "Page.waitForTimeout",
    "Page.waitForFunction",
    "Page.acceptDialog",
    "Page.dismissDialog",
    "Page.focus",
    "Page.press",
    "Page.selectOption",
    "Page.keyboard.press",
    "Page.keyboard.paste",
  ]) {
    assert(names.has(name), `missing public API schema entry: ${name}`);
  }
  assert.equal(names.has("showTaskState"), false);
  assert.equal(names.has("TaskSpace.listPages"), false);
  assert.equal(names.has("TaskSpace.close"), false);
  assert.equal(names.has("Page.scrollBy"), false);
});

test("Page.waitForFunction documents what it resolves to", () => {
  const { summary } = PUBLIC_API_SCHEMA.find(
    (entry) => entry.name === "Page.waitForFunction",
  );
  assert.match(summary, /resolves? to true, not (that|the predicate's) value/i);
  assert.match(summary, /page\.evaluate\(\)/);
});

test("schema-driven option validation rejects unknown and invalid fields", () => {
  validatePublicApiOptions("createTaskSpace", { profileId: "Profile 2" });
  validatePublicApiOptions("taskSpace", { profileId: "Profile 2" });
  validatePublicApiOptions("Page.click", {
    button: "left",
    clickCount: 2,
    delay: 0,
    force: true,
    timeout: 500,
    label: "open account settings",
  });
  validatePublicApiOptions("Page.mouse.wheel", {
    label: "scroll project board",
  });
  validatePublicApiOptions("Page.fetch", { saveAs: "/tmp/image.png" });
  validatePublicApiOptions("Page.screenshot", {
    path: "/tmp/image.png",
    scale: "css",
  });
  validatePublicApiOptions("Page.snapshot", {
    scope: "subtree",
    root: "@21",
  });
  validatePublicApiOptions("TaskSpace.finish", { keep: [] });
  validatePublicApiOptions("TaskSpace.finish", { keep: ["p2"] });
  validatePublicApiOptions("TaskSpace.finish", { keep: "all" });
  for (const waitUntil of [
    "commit",
    "domcontentloaded",
    "load",
    "networkidle",
  ]) {
    validatePublicApiOptions("Page.goto", {
      referer: "https://example.test/source",
      waitUntil,
    });
  }

  assert.throws(
    () => validatePublicApiOptions("createTaskSpace", { profileId: "" }),
    /createTaskSpace profileId must be a non-empty string/,
  );
  assert.throws(
    () => validatePublicApiOptions("taskSpace", { profileId: "" }),
    /taskSpace profileId must be a non-empty string/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.click", { trial: true }),
    /unknown option: trial\. Expected: await page\.click\(selector, \{ button\?, clickCount\?, delay\?, position\?, force\?, timeout\?, label\? \}\)/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.screenshot", { scale: "invalid" }),
    /scale must be one of css/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.screenshot", { scale: "device" }),
    /scale must be one of css/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.goto", { timeout: 0 }),
    /timeout must be a positive number of milliseconds/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.goto", { waitUntil: "interactive" }),
    /waitUntil must be one of commit, domcontentloaded, load, networkidle/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.snapshot", { root: 21 }),
    /root must be a non-empty string/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.waitForFunction", { polling: 0 }),
    /polling must be a positive number of milliseconds/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.click", { button: "primary" }),
    /button must be one of left, middle, right/,
  );
  assert.throws(
    () => validatePublicApiOptions("TaskSpace.finish", { keep: true }),
    /keep must be "all" or an array of unique non-empty Page labels/,
  );
  assert.throws(
    () => validatePublicApiOptions("TaskSpace.finish", { keep: ["p2", "p2"] }),
    /keep must be "all" or an array of unique non-empty Page labels/,
  );
});

test("only actions accept a label they do not show", () => {
  const ignoring = PUBLIC_API_SCHEMA.filter((entry) => entry.ignoresLabel).map(
    (entry) => entry.name,
  );
  assert.deepEqual(ignoring, [
    "Page.goto",
    "Page.reload",
    "Page.fill",
    "Page.selectOption",
    "Page.focus",
    "Page.press",
    "Page.mouse.down",
    "Page.mouse.up",
    "Page.keyboard.press",
    "Page.keyboard.type",
  ]);
  for (const name of ignoring) {
    validatePublicApiOptions(name, { label: "describe this action" });
    assert.equal(
      PUBLIC_API_SCHEMA.find((entry) => entry.name === name).options.label,
      undefined,
      `${name} must not also declare label`,
    );
  }

  assert.throws(
    () => validatePublicApiOptions("Page.fill", { labels: "a typo" }),
    /page\.fill received unknown option: labels/,
  );
  assert.throws(
    () => validatePublicApiOptions("Page.snapshot", { label: "not an action" }),
    /page\.snapshot received unknown option: label/,
  );
});

test("createTaskSpace accepts only valid dedicated proxies and rejects proxy changes on existing profiles", () => {
  const valid = { host: "proxy.test", port: 8080 };
  for (const proxy of [
    valid,
    { host: "::1", port: 1080, scheme: "socks5" },
    { ...valid, scheme: "https", username: "alice", password: "secret" },
  ]) {
    validatePublicApiOptions("createTaskSpace", { proxy });
  }
  for (const proxy of [
    undefined,
    null,
    [],
    {},
    "http://host",
    { ...valid, host: "user:secret@proxy.test" },
    { ...valid, host: "http://host" },
    { ...valid, host: " " },
    { ...valid, port: 0 },
    { ...valid, port: 65536 },
    { ...valid, port: 1.5 },
    { ...valid, scheme: "socks4" },
    { ...valid, username: "" },
    { ...valid, password: "secret" },
    { ...valid, fallbackToDirect: true },
  ]) {
    assert.throws(
      () => validatePublicApiOptions("createTaskSpace", { proxy }),
      /proxy/,
    );
  }
  assert.throws(
    () =>
      validatePublicApiOptions("createTaskSpace", {
        proxy: valid,
        profileId: "Default",
      }),
    /cannot combine/,
  );
  assert.throws(
    () => validatePublicApiOptions("taskSpace", { proxy: valid }),
    /unknown option/,
  );
});
