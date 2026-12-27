import { isIP } from "node:net";

import { egoErrorCode, invokeEgo } from "./ego-errors.js";

export type ProfileProxy = {
  host: string;
  port: number;
  scheme?: "http" | "https" | "socks5";
  username?: string;
  password?: string;
};

function isProxyHost(host: unknown): host is string {
  if (typeof host !== "string" || host.length > 253) return false;
  if (isIP(host)) return true;
  return host
    .split(".")
    .every((label) => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i.test(label));
}

export function validateProfileProxy(
  value: unknown,
): asserts value is ProfileProxy {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new TypeError(
      "createTaskSpace proxy requires { host, port, scheme?, username?, password? }",
    );
  }
  const proxy = value as ProfileProxy;
  const keys = ["host", "port", "scheme", "username", "password"];
  if (Object.keys(proxy).some((key) => !keys.includes(key))) {
    throw new TypeError(
      "createTaskSpace proxy accepts only host, port, scheme, username and password",
    );
  }
  if (!isProxyHost(proxy.host)) {
    throw new TypeError(
      "proxy.host must be a hostname or IP address without a scheme, port or credentials",
    );
  }
  if (!Number.isInteger(proxy.port) || proxy.port < 1 || proxy.port > 65535) {
    throw new TypeError("proxy.port must be an integer from 1 to 65535");
  }
  if (
    proxy.scheme !== undefined &&
    !["http", "https", "socks5"].includes(proxy.scheme)
  ) {
    throw new TypeError("proxy.scheme must be http, https or socks5");
  }
  if (
    proxy.username !== undefined &&
    (typeof proxy.username !== "string" || !proxy.username.trim())
  ) {
    throw new TypeError("proxy.username must be a non-empty string");
  }
  if (
    proxy.password !== undefined &&
    (!proxy.username || typeof proxy.password !== "string")
  ) {
    throw new TypeError(
      "proxy.password must be a string and requires proxy.username",
    );
  }
}

// The native getter serializes the endpoint as one server string, whereas
// applyProfileProxy takes three separate fields. Compare the entire endpoint
// so that additional proxy rules or a DIRECT entry cannot match.
function matchesProxyServer(
  active: Record<string, unknown>,
  requested: ProfileProxy,
): boolean {
  const { host, port, scheme = "http" } = requested;
  if ("server" in active) {
    if (typeof active.server !== "string") return false;
    const server = active.server.toLowerCase();
    const address = host.toLowerCase();
    return (
      server === `${scheme}://${address}:${port}` ||
      (isIP(host) === 6 && server === `${scheme}://[${address}]:${port}`)
    );
  }
  return (
    active.scheme === scheme &&
    typeof active.host === "string" &&
    active.host.toLowerCase() === host.toLowerCase() &&
    active.port === port
  );
}

// Proxy settings apply to a whole profile. Never repurpose a profile that
// could already have user tabs, another agent's spaces or saved credentials.
export async function createWithProxyProfile<T>(
  name: string,
  proxy: ProfileProxy,
  create: (profileId: string) => Promise<T>,
): Promise<T> {
  const ego = globalThis.ego;
  for (const method of [
    "createProfile",
    "applyProfileProxy",
    "getProfileProxy",
    "deleteProfile",
    "createTaskSpace",
  ]) {
    if (typeof ego?.[method] !== "function") {
      throw new Error(
        `createTaskSpace with a proxy requires ego.${method}. Update ego lite before retrying.`,
      );
    }
  }

  const { host, port, scheme = "http", username, password } = proxy;
  const config = {
    host,
    port,
    scheme,
    fallbackToDirect: false,
    ...(username !== undefined && { username }),
    ...(password !== undefined && { password }),
  };
  const profile = await invokeEgo("createProfile", () =>
    ego.createProfile(`Proxy · ${name}`),
  );
  const id = profile?.id;
  if (
    typeof id !== "string" ||
    !id.trim() ||
    id.trim().toLowerCase() === "default"
  ) {
    throw new Error("createProfile did not return a dedicated profile id");
  }

  try {
    let active;
    try {
      await invokeEgo("applyProfileProxy", () =>
        ego.applyProfileProxy(id, config),
      );
      const result = await invokeEgo("getProfileProxy", () =>
        ego.getProfileProxy(id),
      );
      active = result?.proxy;
    } catch (error) {
      // A native diagnostic may echo the proxy configuration.
      if (username === undefined) throw error;
      throw Object.assign(
        new Error("Could not configure the authenticated proxy"),
        {
          error_code: egoErrorCode(error),
        },
      );
    }
    if (active?.fallbackToDirect !== false) {
      throw new Error(
        "Could not confirm that direct fallback is disabled for this proxy",
      );
    }
    if (!matchesProxyServer(active, config)) {
      throw new Error("The browser did not confirm the requested proxy server");
    }
    return await create(id);
  } catch (error) {
    // Roll back only the profile created by this call. The browser refuses
    // deletion while a task is running. Preserve the original failure.
    await invokeEgo("deleteProfile", () => ego.deleteProfile(id)).catch(
      () => {},
    );
    throw error;
  }
}
