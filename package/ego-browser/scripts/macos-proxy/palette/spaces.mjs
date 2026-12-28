// Executed on demand by the named ego-browser service, never in the WebView.
// useTaskSpace only selects an ID in this invocation. Never claim a Space,
// transfer ownership, or send CDP commands to enumerate another profile.
const browser = globalThis.ego;
const { taskSpaces } = await browser.listTaskSpaces();
if (!Array.isArray(taskSpaces)) throw Error("No Space inventory");

const spaces = [];
for (const space of taskSpaces) {
  if (
    !Number.isSafeInteger(space.id) ||
    space.incognito ||
    space.isIncognito ||
    space.isPrivate ||
    space.mode === "incognito"
  ) {
    continue;
  }

  let tabs = space.tabs;
  if (!Array.isArray(tabs) && space.ownership === "agent") {
    try {
      browser.useTaskSpace(space.id);
      const result = await browser.listTabs();
      if (!result?.error) tabs = result?.tabs;
    } catch {
      // The Space may have closed or been handed to the user meanwhile.
    }
  }

  const complete = Array.isArray(tabs);
  const recent = Array.isArray(space.recentTabTitles)
    ? space.recentTabTitles
    : [];
  const items = (complete ? tabs : recent).map((item) => ({
    title: typeof item === "string" ? item : String(item?.title || ""),
    url: complete && typeof item?.url === "string" ? item.url : "",
  }));
  spaces.push({
    id: space.id,
    name: String(space.name || space.taskId || "Space " + space.id),
    ...(!space.name ? { manual: true } : {}),
    complete,
    items: items.filter((item) => item.title || item.url),
  });
}

// The bridge permits duplicate names. Keep the labels unambiguous.
const names = new Set();
const duplicates = new Set();
for (const { name } of spaces) {
  if (names.has(name)) duplicates.add(name);
  names.add(name);
}
for (const space of spaces) {
  if (duplicates.has(space.name)) {
    space.manual = true;
    space.name += " · #" + space.id;
  }
}
console.log("EGO_PALETTE_SPACES=" + JSON.stringify(spaces));
