"use strict";

const $ = (selector) => document.querySelector(selector);
const query = $("#query");
const tabs = $("#tabs");
const web = $("#web");
const options = $("#options");
const picture = $("#picture img");
const post = (action, data = {}) =>
  window.webkit.messageHandlers.palette.postMessage({ action, ...data });
const fold = (s) =>
  s.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().trim();

// A local glyph or an initial keeps the tab list private even behind a proxy.
function glyph(domain, path) {
  switch (domain) {
    case "google.com":
    case "google.fr":
      return path.startsWith("/maps") ? "maps" : "google";
    case "youtube.com":
      return "youtube";
    case "open.spotify.com":
      return "music";
    case "notion.so":
      return "notes";
    default:
      return "";
  }
}
function addGlyph(element, name) {
  if (!name) return;
  const icons = $("#icons").content;
  const icon = icons.getElementById("icon-" + name).cloneNode(true);
  icon.removeAttribute("id");
  element.prepend(icon);
}

function describe(tab) {
  let domain = "",
    address = "",
    icon = "";
  try {
    const url = new URL(tab.url);
    domain = url.hostname.replace(/^www\./, "");
    // Never echo credentials, query strings or fragments in the preview.
    if (url.protocol === "https:" || url.protocol === "http:") {
      const port = url.port ? ":" + url.port : "";
      address = domain + port + (url.pathname === "/" ? "" : url.pathname);
      icon = glyph(domain, url.pathname);
    } else {
      address = url.protocol + (domain ? "//" + domain : "");
    }
  } catch {
    // An opening tab may have no URL yet.
  }
  const title = tab.title || address || "Nouvel onglet";
  return {
    ...tab,
    icon,
    domain,
    title,
    address,
    text: fold([title, tab.url, tab.space].join(" ")),
  };
}

// Use the browser's URL parser for IDNs, ports, IP literals and escaping.
// A bare word remains a search. Never allow a script, file or credentials.
function webAddress(text) {
  const value = text.trim();
  if (!value || /[\u0000-\u001f\\]/.test(value)) return null;
  const explicit = /^https?:\/\//i.test(value);
  const input = value.replace(/^(?:https?:)?\/\//i, "");
  const host = input.split(/[/?#]/, 1)[0];
  if (!host || /[\s@]/.test(host)) return null;
  if (!explicit && /\s/.test(input)) return null;
  if (!explicit && /^[\d.]+(?::\d+)?$/.test(host)) {
    if (!/^\d+(?:\.\d+){3}(?::\d+)?$/.test(host)) return null;
  }
  const local = /^(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$/i.test(host);
  try {
    const prefix = local ? "http://" : "https://";
    const url = new URL(explicit ? value : prefix + input);
    if (!["http:", "https:"].includes(url.protocol)) return null;
    if (url.username || url.password || !url.hostname) return null;
    const name = url.hostname.replace(/\.$/, "");
    if (!name.startsWith("[")) {
      if (!explicit && !local && !name.includes(".")) return null;
      if (name.split(".").some((part) => !part || /^-|-$/.test(part))) {
        return null;
      }
    }
    return url;
  } catch {
    return null;
  }
}

// Only complete, non-private observations from the current browser process
// reach this function. Session IDs survive reordering of the windows.
let previous = new Map();
let recent = [];
function observe(snapshot) {
  const live = new Map();
  const windows = new Map();
  const known = new Set();
  for (const { window, tab, title, url, space, group } of snapshot) {
    windows.set(window, { space, group });
    known.add(window + "\n" + url);
    live.set(tab, { window, tab, title, url });
  }
  for (const [id, old] of previous) {
    if (live.has(id) || !windows.has(old.window)) continue;
    if (!/^https?:\/\//i.test(old.url) || !webAddress(old.url)) continue;
    recent.unshift(old);
  }
  previous = live;
  recent = recent.filter((old) => {
    const key = old.window + "\n" + old.url;
    if (!windows.has(old.window) || known.has(key)) return false;
    known.add(key);
    return true;
  });
  recent.length = Math.min(20, recent.length);
  return recent.map((old) => ({
    ...old,
    ...windows.get(old.window),
    closed: true,
  }));
}

let everySpace = false;
let destination = null;
const invalidAddress = "Vérifie l’adresse et retire les identifiants.";
const closed = $("#closed");
// Native window/tab IDs and SDK Space IDs use different namespaces.
// An inventory row can be selected without inventing an activation key.
let canListSpaces = false;
let scopeRequest = 0;
let inventory = null;
const inventoryBox = $("#inventory");
const spaceRows = $("#spaceRows");
const statusLine = $("#inventoryStatus");

function showInventory(words) {
  spaceRows.replaceChildren();
  inventoryBox.hidden = !everySpace;
  if (!everySpace) return [];
  if (!canListSpaces) {
    statusLine.textContent =
      "Recherche limitée aux fenêtres accessibles sur ce Mac.";
    return [];
  }
  if (inventory === null) {
    statusLine.textContent = "Lecture des Spaces d’ego-lite…";
    return [];
  }
  if (!inventory) {
    statusLine.textContent =
      "Liste indisponible. Clique sur Tous les Spaces pour réessayer.";
    return [];
  }

  const entries = [];
  let partial = false;
  for (const space of inventory) {
    for (const [index, item] of space.items.entries()) {
      const tab = describe({
        ...item,
        inventory: true,
        item: index,
        identity: "space:" + space.id + ":" + index,
        space: space.name,
        group: space.id,
      });
      if (!words.every((word) => tab.text.includes(word))) continue;
      entries.push(tab);
      partial ||= !space.complete;
    }
  }
  const total = inventory.length;
  const count = total + (total === 1 ? " Space" : " Spaces");
  statusLine.textContent = !entries.length
    ? total
      ? count + " · Aucun titre correspondant"
      : "Aucun Space signalé par ego-lite."
    : [
        count,
        partial ? "Titres récents inclus" : "",
        "Sélection via le sélecteur de Spaces",
      ]
        .filter(Boolean)
        .join(" · ");
  return entries.sort(compareSpaces);
}

// Group by stable IDs even when two Spaces use the same display name.
function compareSpaces(a, b) {
  return (
    fold(a.space).localeCompare(fold(b.space), "fr") ||
    String(a.group).localeCompare(String(b.group), "en", { numeric: true })
  );
}
function groupBySpace(items) {
  const opened = items.filter((tab) => !tab.closed).sort(compareSpaces);
  const closed = items.filter((tab) => tab.closed);
  return [...opened, ...closed];
}

function changeScope(enabled) {
  if (everySpace && canListSpaces && inventory === null) post("cancelSpaces");
  inventory = null;
  scopeRequest++;
  if (enabled && canListSpaces) {
    post("listSpaces", { request: scopeRequest });
  }
  everySpace = enabled;
  $("#current").setAttribute("aria-pressed", String(!enabled));
  $("#scope").setAttribute("aria-pressed", String(enabled));
  render();
  query.focus();
}
$("#current").onclick = () => changeScope(false);
$("#scope").onclick = () => changeScope(true);

let all = [],
  matches = [],
  rows = [],
  selected = 0,
  busy = false;
const preview = () => $("main").classList.contains("preview");

function resize() {
  post("resize", {
    width: preview() ? 720 : 610,
    height: Math.ceil($("main").getBoundingClientRect().height),
  });
}
new ResizeObserver(resize).observe($("main"));

function showOptions(open) {
  options.hidden = !open;
  $("#gear").setAttribute("aria-expanded", String(open));
}

function showAccess(issue) {
  $("#accessHelp").hidden = !issue;
  $("#accessStatus").textContent = !issue
    ? "Changement de Space autorisé par macOS"
    : issue === "event-access-required"
      ? "macOS bloque l’envoi des clics et des raccourcis"
      : "Accès non reconnu pour cette version d’Ego Palette";
}

function setMode(enabled, capture, supported) {
  $("main").classList.toggle("preview", enabled);
  $("aside").hidden = !enabled;
  $('input[value="preview"]').checked = enabled;
  $('input[value="compact"]').checked = !enabled;
  $("#pictures").hidden = !enabled || !supported;
  $("#capture").checked = enabled && capture && supported;
  if (!$("#capture").checked) {
    for (const item of all) delete item.image;
  }
  resize();
}

function showPreview() {
  const direct = destination && describe({ url: destination.href });
  const tab = matches[selected] || direct;
  const q = query.value.trim();
  picture.hidden = !tab?.image;
  if (tab?.image) picture.src = tab.image;
  else picture.removeAttribute("src");
  $("#picture span").textContent = tab
    ? tab.domain || tab.space
    : q
      ? "Google"
      : "+";
  addGlyph($("#picture span"), tab ? tab.icon : q ? "google" : "");
  $("#name").textContent = tab ? tab.title : q || "Nouvel onglet";
  $("#address").textContent = tab?.closed
    ? tab.url
    : tab
      ? tab.address
      : q
        ? "google.com"
        : "";
  $("#source").textContent = tab?.space || "Dans le Space actif";
}

function select(index, scroll = false) {
  rows[selected]?.setAttribute("aria-selected", "false");
  selected = (index + rows.length) % rows.length;
  const row = rows[selected];
  row.setAttribute("aria-selected", "true");
  query.setAttribute("aria-activedescendant", row.id);
  if (scroll) row.scrollIntoView({ block: "nearest" });
  if (preview()) showPreview();
}

function run(index) {
  if (busy) return;
  busy = true;
  const tab = matches[index];
  if (tab?.inventory) {
    select(index);
    post("reveal", {
      request: scopeRequest,
      spaceID: tab.group,
      item: tab.item,
    });
  } else if (tab?.closed) {
    post("reopen", { window: tab.window, url: tab.url });
  } else if (tab) {
    post("activate", { key: tab.key });
  } else if (destination) {
    post("navigate", { url: destination.href });
  } else if (/^https?:\/\//i.test(query.value.trim())) {
    showError(invalidAddress);
  } else {
    post("search", { query: query.value.trim() });
  }
}

function render() {
  const q = query.value.trim();
  const words = fold(q).split(/\s+/);
  destination = webAddress(q);
  matches = all.filter(
    (t) =>
      (everySpace || t.group === 0) && words.every((w) => t.text.includes(w)),
  );
  if (everySpace) matches = groupBySpace(matches);
  const direct = matches;
  matches = [...showInventory(words), ...direct];
  const opened = direct.filter((t) => !t.closed).length;
  const closedCount = direct.length - opened;
  $("#recent").hidden = !closedCount;
  $("#closedLabel").textContent = "Fermés récemment · " + closedCount;
  closed.replaceChildren();
  $("#clear").hidden = !query.value;
  $("#count").textContent = everySpace
    ? "Onglets par Space"
    : opened
      ? "Onglets ouverts · " + opened
      : "Aucun onglet ouvert";
  $("#directLabel").hidden = !everySpace;
  $("#directLabel").textContent = opened
    ? "Accès direct · " + opened
    : "Aucun accès direct";
  tabs.replaceChildren();
  web.replaceChildren();
  let previousGroup;
  rows = [...matches, null].map((tab, i) => {
    const row = $("#row").content.firstElementChild.cloneNode(true);
    row.id = "result-" + i;
    if (tab) {
      const group = (tab.inventory ? "space:" : "window:") + tab.group;
      if (everySpace && !tab.closed && previousGroup !== group) {
        const heading = document.createElement("div");
        heading.className = "space-heading";
        heading.setAttribute("role", "presentation");
        heading.textContent = tab.space;
        const container = tab.inventory ? spaceRows : tabs;
        container.append(heading);
        previousGroup = group;
      }
      const icon = row.querySelector(".icon");
      if (tab.icon) addGlyph(icon, tab.icon);
      else {
        icon.textContent = Array.from(tab.domain || tab.title)[0].toUpperCase();
      }
      row.querySelector("strong").textContent = tab.title;
      const detail = row.querySelector("small");
      detail.textContent = tab.closed ? tab.url : tab.domain;
      const space = row.querySelector(".space");
      space.textContent = tab.space;
      space.dataset.color = String(tab.group % 4);
      row.title = [tab.title, tab.address, tab.space]
        .filter(Boolean)
        .join(" · ");
      if (tab.inventory) {
        row.setAttribute("aria-describedby", "inventoryStatus");
        row.title += " · Afficher dans ce Space";
        spaceRows.append(row);
      } else if (tab.closed) {
        row.title = "Rouvrir · " + tab.url + " · " + tab.space;
        closed.append(row);
      } else {
        tabs.append(row);
      }
    } else if (destination) {
      row.querySelector(".icon").textContent = "↗";
      row.querySelector("strong").textContent = "Ouvrir " + q;
      row.title = destination.href;
      web.append(row);
    } else if (/^https?:\/\//i.test(q)) {
      row.querySelector(".icon").textContent = "!";
      row.querySelector("strong").textContent = "Adresse web non valide";
      web.append(row);
    } else {
      if (q) addGlyph(row.querySelector(".icon"), "google");
      else row.querySelector(".icon").textContent = "+";
      row.querySelector("strong").textContent = q
        ? "Rechercher « " + q + " » sur Google"
        : "Ouvrir un nouvel onglet";
      web.append(row);
    }
    row.onpointermove = (event) => {
      if ((event.movementX || event.movementY) && selected !== i) select(i);
    };
    row.onfocus = () => select(i);
    row.onclick = () => run(i);
    return row;
  });
  tabs.scrollTop = 0;
  closed.scrollTop = 0;
  spaceRows.scrollTop = 0;
  select(destination ? matches.length : 0);
}

function showError(message) {
  busy = false;
  $("#error").textContent = message;
  $("#error").hidden = !message;
}
let canCapture = false;

window.palette = {
  observe,
  spaces(request, spaces) {
    if (!everySpace || request !== scopeRequest || !canListSpaces) return;
    inventory = Array.isArray(spaces) ? spaces : false;
    // A reply must not move the selection while the user is typing.
    const current = matches[selected];
    const webSelected = selected === matches.length;
    render();
    const index = matches.findIndex((tab) =>
      current?.inventory
        ? tab.identity === current.identity
        : current?.closed
          ? tab.closed &&
            tab.window === current.window &&
            tab.url === current.url
          : current && !tab.inventory && !tab.closed && tab.key === current.key,
    );
    if (webSelected) select(matches.length);
    else if (index >= 0) select(index);
    resize();
  },
  open(state) {
    const history = state.trackable ? observe(state.tabs) : [];
    all = [...state.tabs, ...history].map(describe);
    query.value = "";
    canCapture = state.canCapture;
    $("#visualOption").hidden = !canCapture;
    $("#visual").checked = canCapture && Boolean(state.visual);
    showError(state.error || "");
    showAccess(state.accessIssue);
    showOptions(false);
    setMode(Boolean(state.preview), state.capture, canCapture);
    changeScope(false);
    canListSpaces = Boolean(state.canListSpaces);
    resize();
  },
  image(key, image) {
    if (!$("#capture").checked) return;
    const tab = all.find((t) => t.key === key);
    if (tab) tab.image = image;
    if (tab && tab === matches[selected]) showPreview();
  },
  error: showError,
  accessBlocked(issue) {
    busy = false;
    showAccess(issue);
    showOptions(true);
    resize();
  },
  visualDenied() {
    $("#visual").checked = false;
    showError(
      "Autorise Ego Palette dans Enregistrement de l’écran, relance la palette et réactive cette option.",
    );
  },
  captureDenied() {
    $("#capture").checked = false;
    showError(
      "Miniatures désactivées. Autorise la capture dans les réglages macOS et relance la palette.",
    );
  },
  clear() {
    scopeRequest++;
    everySpace = false;
    canListSpaces = false;
    inventory = null;
    all = [];
    query.value = "";
    showError("");
    render();
    picture.removeAttribute("src");
  },
};

$("#openAccessibility").onclick = () => post("openAccessibility");
$("#showPalette").onclick = () => post("showPalette");
$("#gear").onclick = () => {
  showOptions(options.hidden);
  if (options.hidden) query.focus();
  else $('input[name="mode"]:checked').focus();
};
options.onchange = (event) => {
  if (event.target === $("#visual")) {
    post("visual", { enabled: event.target.checked });
    return;
  }
  setMode(
    $('input[value="preview"]').checked,
    $("#capture").checked,
    canCapture,
  );
  post("settings", { preview: preview(), capture: $("#capture").checked });
  if (preview()) showPreview();
  else picture.removeAttribute("src");
  resize();
};
$("#clear").onclick = () => {
  query.value = "";
  render();
  query.focus();
};
$("#escape").onclick = () => post("cancel");
query.oninput = () => {
  if ($("#error").textContent === invalidAddress) {
    showError("");
  }
  render();
};
document.addEventListener("keydown", (event) => {
  if (event.isComposing || event.defaultPrevented) return;
  if (event.key === "Escape") {
    event.preventDefault();
    post("cancel");
  } else if (event.metaKey && event.key === ",") {
    event.preventDefault();
    $("#gear").click();
  } else if (
    event.target === query ||
    event.target.closest('[role="option"]')
  ) {
    if (event.key === "ArrowUp" || event.key === "ArrowDown") {
      event.preventDefault();
      query.focus();
      select(selected + (event.key === "ArrowDown" ? 1 : -1), true);
    } else if (event.key === "Enter") {
      event.preventDefault();
      run(event.metaKey ? matches.length : selected);
    }
  }
});
