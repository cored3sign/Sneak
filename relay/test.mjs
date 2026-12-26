// Runs the shared end-to-end tests against the internet server, and its own tests, on
// this computer with throwaway storage. With GODOT set, the headset app plays on it too.
import { spawn } from "node:child_process";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { startRelay } from "./dev.mjs";

await import("./build.mjs");
process.env.RELAY_BUILT = "1"; // passed on to every server started from here

const store = await fs.mkdtemp(path.join(os.tmpdir(), "sneak-relay-"));
const run = (args, env = {}) => new Promise((ok) => {
  spawn(process.execPath, args, { stdio: "inherit", env: { ...process.env, ...env } }).on("exit", (code) => ok(code ?? 1));
});
let failed = true;
try {
  const codes = await Promise.all([
    (async () => {
      const relay = await startRelay({ port: 18811, store });
      const code = await run(["--test", "--test-timeout=60000", "--test-force-exit", "server/server.test.js"], { BASE: relay.base });
      if (code) console.error(relay.log().slice(-4000));
      await relay.stop();
      return code;
    })(),
    run(["--test", "--test-timeout=60000", "--test-force-exit", "relay/restart.test.mjs"]),
    ...(process.env.GODOT ? [run(["quest/tests/play.mjs", process.env.GODOT], { RELAY: "1", TEST_PORT: "18821" })] : []),
  ]);
  failed = codes.some(Boolean);
} catch (err) {
  console.error(err.message);
}
await fs.rm(store, { recursive: true, force: true });
process.exit(failed ? 1 : 0);
