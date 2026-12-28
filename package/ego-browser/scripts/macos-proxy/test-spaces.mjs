// node scripts/macos-proxy/test-spaces.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { runInNewContext } from "node:vm";

const path = new URL("./palette/spaces.mjs", import.meta.url);
const script = await readFile(path, "utf8");

async function inventory(ego) {
  const lines = [];
  await runInNewContext("(async () => {\n" + script + "\n})()", {
    ego,
    console: { log: (line) => lines.push(line) },
  });
  assert.equal(lines.length, 1);
  const prefix = "EGO_PALETTE_SPACES=";
  assert.ok(lines[0].startsWith(prefix));
  return JSON.parse(lines[0].slice(prefix.length));
}

test("read hidden Spaces without claiming user or private tabs", async () => {
  const taskSpaces = [
    {
      id: 1,
      name: "Notes",
      ownership: "user",
      recentTabTitles: ["Plan", "Docs"],
      profileId: "Default",
    },
    { id: 2, name: "Notes", ownership: "agent", recentTabTitles: ["Old"] },
    { id: 3, ownership: "agent", recentTabTitles: ["Handed off"] },
    { id: 4, ownership: "agent", isIncognito: true },
    { id: 5, ownership: "agent", recentTabTitles: ["Closed"] },
    { id: 6, ownership: "user", recentTabTitles: [] },
  ];
  const selected = [];
  const result = await inventory({
    listTaskSpaces: async () => ({ taskSpaces }),
    useTaskSpace: (id) => selected.push(id),
    async listTabs() {
      if (selected.at(-1) === 3) return { error: "manual_takeover" };
      if (selected.at(-1) === 5) throw Error("Gone");
      return {
        tabs: [{ title: "Live", url: "https://example.org", targetId: "x" }],
      };
    },
  });
  assert.deepEqual(selected, [2, 3, 5]);
  assert.deepEqual(
    result.map((space) => space.id),
    [1, 2, 3, 5, 6],
  );
  assert.deepEqual(result[0], {
    id: 1,
    name: "Notes · #1",
    manual: true,
    complete: false,
    items: [
      { title: "Plan", url: "" },
      { title: "Docs", url: "" },
    ],
  });
  assert.deepEqual(result[1], {
    id: 2,
    name: "Notes · #2",
    manual: true,
    complete: true,
    items: [{ title: "Live", url: "https://example.org" }],
  });
  assert.equal(result[2].items[0].title, "Handed off");
  assert.equal(result[3].items[0].title, "Closed");
  assert.deepEqual(result[4].items, []);
});

test("distinguish an empty inventory from a failed lookup", async () => {
  assert.deepEqual(
    await inventory({ listTaskSpaces: () => ({ taskSpaces: [] }) }),
    [],
  );
  await assert.rejects(
    inventory({ listTaskSpaces: () => ({ error: "unavailable" }) }),
    /No Space inventory/,
  );
});
