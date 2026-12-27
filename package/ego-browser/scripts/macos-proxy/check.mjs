// Run through ego-proxy check. Both proxies answer locally without forwarding
// requests. A direct connection cannot resolve the reserved .invalid hostname.
const { createServer } = await import("node:http");
const { randomUUID } = await import("node:crypto");
const tag = randomUUID();
const target = `http://${tag}.invalid:8123/check`;
const probes = [];
const original = new Set((await profiles()).map(({ id }) => id));

try {
  for (const label of ["a", "b"]) {
    const name = `check-${tag}-${label}`;
    const server = createServer((request, response) => {
      if (request.url !== target) {
        response.writeHead(404).end();
        return;
      }
      response.writeHead(200, {
        "Content-Type": "text/html",
        "Cache-Control": "no-store",
      });
      response.end(`<title>${name}</title>`);
    });
    server.on("connect", (_, socket) => socket.destroy());
    const probe = { server, name };
    probes.push(probe);
    await new Promise((resolve, reject) => {
      server.once("error", reject);
      server.listen(0, "127.0.0.1", resolve);
    });
    probe.task = await createTaskSpace(name, {
      proxy: { host: "127.0.0.1", port: server.address().port },
    });
    const space = (await listTaskSpaces()).find(
      (s) => s.id === probe.task.spaceId,
    );
    if (!space?.profileId || original.has(space.profileId)) {
      throw new Error("Missing dedicated profile");
    }
    probe.id = space.profileId;
  }
  if (probes[0].id === probes[1].id) throw new Error("Shared proxy profile");
  // Navigate after both profiles have been configured to catch cross-talk.
  for (const { task, name } of probes) {
    const page = task.page("p1");
    await page.goto(target);
    if ((await page.title()) !== name)
      throw new Error("Unexpected proxy response");
  }
  console.log("OK: two Spaces reached different local HTTP proxies.");
} finally {
  for (const { server, task, id, name } of probes) {
    server.close();
    server.closeAllConnections();
    if (!task) continue;
    try {
      const result = await task.finish({ keep: [] });
      const profile = (await profiles()).find((p) => p.id === id);
      if (!result.closedSpace || profile?.name !== `Proxy · ${name}`) {
        throw new Error("Profile is still in use or its name changed");
      }
      const deleted = await globalThis.ego.deleteProfile(id);
      if (deleted?.error) throw new Error(deleted.error);
    } catch (error) {
      console.warn(`Check the temporary profile for ${name}: ${error.message}`);
    }
  }
}
