---
name: ego-browser
description: Use ego lite on macOS to browse websites, operate tabs and create Spaces with separate proxies in the dedicated ego-proxy instance.
---

Run `"$HOME/.local/bin/ego-proxy" skill` before browser work and after
conversation compaction. Read the full guide through its end marker.

Run every browser round with `"$HOME/.local/bin/ego-proxy" nodejs`,
including resume, handoff and finish. The launcher selects the
`wordeur-proxy` service and this fork's SDK. Plain `ego-browser nodejs`
selects another service.

```bash
"$HOME/.local/bin/ego-proxy" nodejs <<'JS'
const task = await createTaskSpace("Recherche")
console.log(await task.tabs())
JS
```

For a new Space with a proxy, pass the user's endpoint in the options.
A new proxy creates its own persistent profile and cookies.

```js
const task = await createTaskSpace("Nord", {
  proxy: { scheme: "socks5", host: "127.0.0.1", port: 8101 }
})
```

Resume with `await useTaskSpace("Nord")` on the same launcher. Proxy
settings cover browser traffic in that profile. Use the guide's Page
operations for website work.
