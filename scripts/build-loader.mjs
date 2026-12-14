import fs from "node:fs";
import path from "node:path";

const ROOT = process.cwd();
const ROBLOX_DIR = path.join(ROOT, "roblox");
const OUT_FILE = path.join(ROOT, "dist", "loader.lua");

const WORKER_URL =
  process.env.WORKER_URL || "https://youtube-music-to-rblx.jpjgho.workers.dev";
const CLIENT_KEY =
  process.env.CLIENT_KEY || "ytm-rblx-v8-9f3a7c2e1d4b8056";

function collectLuaFiles(dir, base = dir) {
  const results = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...collectLuaFiles(full, base));
    } else if (entry.name.endsWith(".lua")) {
      const rel = path.relative(base, full).replace(/\\/g, "/");
      results.push({ rel, full });
    }
  }
  return results;
}

const files = collectLuaFiles(ROBLOX_DIR);
const modules = files.filter((f) => f.rel !== "main.lua");
const mainFile = files.find((f) => f.rel === "main.lua");

if (!mainFile) {
  throw new Error("roblox/main.lua not found");
}

const chunks = [];
chunks.push("-- YouTube Music for Roblox (youtube-music-to-rblx)");
chunks.push("-- Auto-generated self-contained bundle. Do not edit dist/loader.lua directly.");
chunks.push("");
chunks.push("local __YTM_MODULES = {}");
chunks.push("local __YTM_CACHE = {}");
chunks.push("local function require(name)");
chunks.push("  if __YTM_CACHE[name] ~= nil then return __YTM_CACHE[name] end");
chunks.push("  local fn = __YTM_MODULES[name]");
chunks.push('  assert(fn, "Missing bundled module: " .. tostring(name))');
chunks.push("  local res = fn()");
chunks.push("  __YTM_CACHE[name] = res");
chunks.push("  return res");
chunks.push("end");
chunks.push("");

for (const mod of modules) {
  const modName = mod.rel.replace(/\.lua$/, "");
  let src = fs.readFileSync(mod.full, "utf8");
  if (modName === "core/config") {
    src = src.replace("__WORKER_URL__", WORKER_URL).replace("__CLIENT_KEY__", CLIENT_KEY);
  }
  chunks.push(`__YTM_MODULES["${modName}"] = function()`);
  chunks.push(src);
  chunks.push("end");
  chunks.push("");
}

chunks.push("-- Entry point: main.lua");
chunks.push(fs.readFileSync(mainFile.full, "utf8"));

fs.mkdirSync(path.dirname(OUT_FILE), { recursive: true });
fs.writeFileSync(OUT_FILE, chunks.join("\n"), "utf8");

console.log(
  `Bundled ${modules.length} modules + main.lua -> ${path.relative(ROOT, OUT_FILE)} (Worker: ${WORKER_URL})`
);
