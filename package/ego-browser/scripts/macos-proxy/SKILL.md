---
name: ego-proxy
description: Use when the user asks to open ego lite Spaces with proxies on macOS, including several proxies in one dedicated browser instance.
---

Run `"$HOME/.local/bin/ego-proxy" skill` for the installed SDK guide. Use
`"$HOME/.local/bin/ego-proxy" nodejs` for every round, including resume and
finish. Plain `ego-browser` may connect to a different instance.

Use the proxy endpoints the user provides. Each new proxied Space gets a
persistent profile with its own cookies. Replace both sample endpoints.

```bash
"$HOME/.local/bin/ego-proxy" nodejs <<'JS'
const a = await createTaskSpace("north", { proxy: { host: "127.0.0.1", port: 8101 } })
const b = await createTaskSpace("south", { proxy: { scheme: "socks5", host: "127.0.0.1", port: 8102 } })
JS
```

Continue with `await useTaskSpace("north")`. Keep credentials out of commands
and logs. Let the user handle proxy prompts. Stop if proxy setup fails.
Only browser traffic in that profile uses the proxy. Use Page operations
for the task, since Node network calls run separately.
