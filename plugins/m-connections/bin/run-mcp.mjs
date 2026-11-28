#!/usr/bin/env node
// Starts an MCP server with secrets from ~/.config/magik/<name>.env on Linux, macOS and Windows.
// Usage: node run-mcp.mjs <sentry|bitbucket>
// Errors go to stderr (visible in the /mcp logs); stdout belongs to the MCP protocol.
// Codes: 2 unknown server, 3 missing/incomplete .env file, 4 no Node of the required version.
// MAGIK_MCP_DRY_RUN=1: prints the chosen Node and package instead of starting (setup check).
// MAGIK_MCP_TEST=1: looks only in nvm (not the launcher's Node or system directories); for tests.
import { spawn, spawnSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { homedir } from "node:os";
import { delimiter, dirname, join } from "node:path";

const SERVERS = {
  sentry: { pkg: "@sentry/mcp-server@0.48.0", need: [22, 15], required: ["SENTRY_AUTH_TOKEN", "SENTRY_HOST"] },
  bitbucket: { pkg: "@aashari/mcp-server-atlassian-bitbucket@3.1.0", need: [18, 0], required: ["ATLASSIAN_USER_EMAIL", "ATLASSIAN_API_TOKEN"] },
};
const isWin = process.platform === "win32";
const die = (code, msg) => { process.stderr.write(`m-connections: ${msg}\n`); process.exit(code); };

const name = process.argv[2] ?? "";
const server = SERVERS[name];
if (!server) die(2, `unknown server '${name}'`);

const configDir = process.env.MAGIK_CONFIG_DIR || join(homedir(), ".config", "magik");
const envFile = join(configDir, `${name}.env`);
if (!existsSync(envFile)) die(3, `missing ${envFile}; see the setup-${name} guide (plugin m-connections)`);

// KEY=VALUE, optionally `export` and quotes; CRLF and BOM (Notepad on Windows) are fine.
const vars = {};
for (const raw of readFileSync(envFile, "utf8").replace(/^\uFEFF/, "").split(/\r?\n/)) {
  const m = raw.trim().match(/^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$/);
  if (!m) continue;
  vars[m[1]] = m[2].trim().replace(/^(["'])(.*)\1$/, "$2");
}
for (const v of server.required) if (!vars[v]) die(3, `empty ${v} in ${envFile}`);

// Node >= the required version: first the one that started the launcher, then typical install
// locations (nvm, nvm-windows, the Windows installer, Homebrew, Volta), newest version first.
const [needMajor, needMinor] = server.need;
const verOk = (ver) => {
  const [ma, mi] = ver.replace(/^v/, "").split(".").map(Number);
  return ma > needMajor || (ma === needMajor && mi >= needMinor);
};
const nodeExe = (dir) => join(dir, isWin ? "node.exe" : "node");
const versionOf = (dir) => {
  if (!existsSync(nodeExe(dir))) return null;
  const r = spawnSync(nodeExe(dir), ["-v"], { encoding: "utf8" });
  return r.status === 0 ? r.stdout.trim() : null;
};
const versionDirs = (base, suffix) => {
  if (!base || !existsSync(base)) return [];
  return readdirSync(base)
    .filter((d) => /^v\d+\.\d+\.\d+$/.test(d))
    .sort((a, b) => {
      const pa = a.slice(1).split(".").map(Number), pb = b.slice(1).split(".").map(Number);
      return pb[0] - pa[0] || pb[1] - pa[1] || pb[2] - pa[2];
    })
    .map((d) => join(base, d, suffix));
};

let nodeDir = null;
const testMode = Boolean(process.env.MAGIK_MCP_TEST);
if (!testMode && verOk(process.version)) nodeDir = dirname(process.execPath);
if (!nodeDir) {
  const home = homedir();
  const candidates = [
    ...versionDirs(join(process.env.NVM_DIR || join(home, ".nvm"), "versions", "node"), "bin"),
    ...versionDirs(process.env.NVM_HOME, ""),
    ...(testMode ? [] : [
      process.env.NVM_SYMLINK,
      process.env.ProgramFiles && join(process.env.ProgramFiles, "nodejs"),
      "/opt/homebrew/bin",
      "/usr/local/bin",
      join(home, ".volta", "bin"),
    ]),
  ].filter(Boolean);
  nodeDir = candidates.find((d) => { const v = versionOf(d); return v && verOk(v); }) ?? null;
}
if (!nodeDir) die(4, `Node >= ${needMajor}.${needMinor} is required (e.g. nvm install ${needMajor})`);

// npx through the npm script run by Node; works on Windows too, where npx is a .cmd file.
const npxCli = [
  join(nodeDir, "node_modules", "npm", "bin", "npx-cli.js"),
  join(nodeDir, "..", "lib", "node_modules", "npm", "bin", "npx-cli.js"),
].find(existsSync);

if (process.env.MAGIK_MCP_DRY_RUN) {
  process.stdout.write(`node: ${nodeExe(nodeDir)}\nnpx: ${npxCli ?? "npx from PATH"}\npackage: ${server.pkg}\n`);
  process.exit(0);
}

// On Windows the variable is usually called `Path`: extend the existing key, do not create a second one.
const env = { ...process.env, ...vars };
const pathKey = Object.keys(env).find((k) => k.toUpperCase() === "PATH") ?? "PATH";
env[pathKey] = nodeDir + delimiter + (env[pathKey] ?? "");
const child = npxCli
  ? spawn(nodeExe(nodeDir), [npxCli, "-y", server.pkg], { stdio: "inherit", env })
  : spawn(isWin ? "npx.cmd" : "npx", ["-y", server.pkg], { stdio: "inherit", env, shell: isWin });
child.on("error", (e) => die(5, `failed to start npx: ${e.message}`));
child.on("exit", (code, signal) => process.exit(code ?? (signal ? 1 : 0)));
for (const sig of ["SIGINT", "SIGTERM"]) process.on(sig, () => child.kill(sig));
