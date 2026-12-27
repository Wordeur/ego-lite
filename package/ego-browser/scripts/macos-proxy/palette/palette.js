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
      address = domain + (url.pathname === "/" ? "" : url.pathname);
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
  const tab = matches[selected];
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
  $("#address").textContent = tab ? tab.address : q ? "google.com" : "";
  $("#source").textContent = tab ? tab.space : "Dans le Space actif";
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
  if (tab) post("activate", { key: tab.key });
  else post("search", { query: query.value.trim() });
}

function render() {
  const q = query.value.trim();
  const words = fold(q).split(/\s+/);
  matches = all.filter((t) => words.every((w) => t.text.includes(w)));
  $("#clear").hidden = !query.value;
  $("#count").textContent = matches.length
    ? "Onglets ouverts · " + matches.length
    : "Aucun onglet trouvé";
  tabs.replaceChildren();
  web.replaceChildren();
  rows = [...matches, null].map((tab, i) => {
    const row = $("#row").content.firstElementChild.cloneNode(true);
    row.id = "result-" + i;
    if (tab) {
      const icon = row.querySelector(".icon");
      if (tab.icon) addGlyph(icon, tab.icon);
      else {
        icon.textContent = Array.from(tab.domain || tab.title)[0].toUpperCase();
      }
      row.querySelector("strong").textContent = tab.title;
      row.querySelector("small").textContent = tab.domain;
      const space = row.querySelector(".space");
      space.textContent = tab.space;
      space.dataset.color = String(tab.group % 4);
      row.title = [tab.title, tab.address, tab.space]
        .filter(Boolean)
        .join(" · ");
      tabs.append(row);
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
  select(0);
}

function showError(message) {
  busy = false;
  $("#error").textContent = message;
  $("#error").hidden = !message;
}
let canCapture = false;

window.palette = {
  open(state) {
    all = state.tabs.map(describe);
    query.value = "";
    canCapture = state.canCapture;
    showError(state.error || "");
    showOptions(false);
    setMode(Boolean(state.preview), state.capture, canCapture);
    render();
    resize();
    query.focus();
  },
  image(key, image) {
    if (!$("#capture").checked) return;
    const tab = all.find((t) => t.key === key);
    if (tab) tab.image = image;
    if (tab && tab === matches[selected]) showPreview();
  },
  error: showError,
  captureDenied() {
    $("#capture").checked = false;
    showError(
      "Miniatures désactivées. Autorise la capture dans les réglages macOS et relance la palette.",
    );
  },
  clear() {
    all = [];
    query.value = "";
    showError("");
    render();
    picture.removeAttribute("src");
  },
};

$("#gear").onclick = () => {
  showOptions(options.hidden);
  if (options.hidden) query.focus();
  else $('input[name="mode"]:checked').focus();
};
options.onchange = () => {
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
query.oninput = render;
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
