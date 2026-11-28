import { createHash } from "node:crypto"
import {
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs"
import { homedir } from "node:os"
import { dirname, join, resolve } from "node:path"
import { fileURLToPath, pathToFileURL } from "node:url"

const MIN_LOCK_VERSION = 3

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value)
}

function isLocalSource(source) {
  return (
    source.startsWith("/") ||
    source.startsWith("~/") ||
    source.startsWith("./") ||
    source.startsWith("../") ||
    source.startsWith("file:")
  )
}

function normalizeSpec(name, { source, skillName, ref }) {
  const entry = { source }
  if (skillName && skillName !== name) entry.skillName = skillName
  if (ref) entry.ref = ref
  return {
    name,
    source,
    ...(entry.skillName ? { skillName: entry.skillName } : {}),
    ...(entry.ref ? { ref: entry.ref } : {}),
    value: JSON.stringify(entry),
  }
}

function liveDeclarations(lock) {
  if (!isPlainObject(lock) || typeof lock.version !== "number") {
    throw new Error("Invalid skills lockfile; expected version and skills.")
  }
  if (lock.version < MIN_LOCK_VERSION) {
    throw new Error(
      `Unsupported skills lockfile version ${lock.version}; expected >= ${MIN_LOCK_VERSION}.`
    )
  }
  if (!isPlainObject(lock.skills)) {
    throw new Error(
      "Expected an explicit skills object in the lockfile; refusing to infer deletions."
    )
  }

  const entries = new Map()
  for (const [name, raw] of Object.entries(lock.skills)) {
    if (!isPlainObject(raw)) {
      throw new Error(`Invalid lockfile entry for skill ${name}.`)
    }
    if (raw.sourceType === "local") continue
    const source =
      raw.sourceType === "github"
        ? raw.source
        : raw.sourceUrl || raw.source
    if (typeof source !== "string" || !source.trim()) {
      throw new Error(`Missing source for skill ${name}.`)
    }
    if (isLocalSource(source)) continue
    if (raw.skillName !== undefined && typeof raw.skillName !== "string") {
      throw new Error(`Invalid skillName for skill ${name}.`)
    }
    if (raw.ref !== undefined && typeof raw.ref !== "string") {
      throw new Error(`Invalid ref for skill ${name}.`)
    }
    entries.set(
      name,
      normalizeSpec(name, {
        source,
        skillName: raw.skillName,
        ref: raw.ref,
      })
    )
  }
  return entries
}

function manifestDeclarations(skills) {
  if (!isPlainObject(skills)) {
    throw new Error(
      "Expected an explicit skills object in the manifest; refusing to infer deletions."
    )
  }

  const entries = new Map()
  for (const [source, list] of Object.entries(skills)) {
    if (!Array.isArray(list)) {
      throw new Error(`Expected an array of skills for source ${source}.`)
    }
    for (const item of list) {
      let name, skillName, ref
      if (typeof item === "string") {
        name = item
      } else if (isPlainObject(item) && typeof item.name === "string") {
        if (
          Object.keys(item).some(
            (key) => !["name", "skillName", "ref"].includes(key)
          )
        ) {
          throw new Error(
            `Unknown fields in manifest entry for ${item.name}; review the manifest manually.`
          )
        }
        if (item.skillName !== undefined && typeof item.skillName !== "string") {
          throw new Error(`Invalid skillName for manifest entry ${item.name}.`)
        }
        if (item.ref !== undefined && typeof item.ref !== "string") {
          throw new Error(`Invalid ref for manifest entry ${item.name}.`)
        }
        ;({ name, skillName, ref } = item)
      } else {
        throw new Error(`Invalid skill declaration under ${source}.`)
      }
      if (!name.trim()) {
        throw new Error(`Empty skill name under ${source}.`)
      }
      if (entries.has(name)) {
        throw new Error(`Duplicate skill declaration for ${name}.`)
      }
      entries.set(name, normalizeSpec(name, { source, skillName, ref }))
    }
  }
  return entries
}

function readLiveLock(path) {
  if (!lstatSync(path).isFile()) {
    throw new Error(
      `Expected a regular lockfile at ${path}; replace the symlink with a regular file before watching it.`
    )
  }
  const text = readFileSync(path, "utf8")
  let parsed
  try {
    parsed = JSON.parse(text)
  } catch {
    throw new Error(`Invalid JSON at ${path}; nothing captured.`)
  }
  return { text, skills: liveDeclarations(parsed) }
}

function readManifest(path) {
  if (!lstatSync(path).isFile()) {
    throw new Error(`Expected a regular manifest file at ${path}.`)
  }
  const text = readFileSync(path, "utf8")
  let parsed
  try {
    parsed = JSON.parse(text)
  } catch {
    throw new Error(`Invalid JSON at ${path}; nothing captured.`)
  }
  if (!isPlainObject(parsed)) {
    throw new Error(`Expected a JSON object at ${path}.`)
  }
  return { text, data: parsed, skills: manifestDeclarations(parsed.skills) }
}

function serializeSkillsMap(entries) {
  const grouped = new Map()
  for (const item of entries.values()) {
    const list = grouped.get(item.source) ?? []
    list.push(item)
    grouped.set(item.source, list)
  }
  const result = {}
  for (const source of [...grouped.keys()].sort()) {
    result[source] = grouped
      .get(source)
      .sort((a, b) => a.name.localeCompare(b.name))
      .map((item) => {
        if (!item.skillName && !item.ref) return item.name
        return {
          name: item.name,
          ...(item.skillName ? { skillName: item.skillName } : {}),
          ...(item.ref ? { ref: item.ref } : {}),
        }
      })
  }
  return result
}

function changes(before, after) {
  const result = []
  for (const [name, item] of before) {
    const next = after.get(name)
    if (!next) result.push({ name, kind: "remove", source: item.source })
    else if (next.value !== item.value)
      result.push({ name, kind: "update", source: next.source })
  }
  for (const [name, item] of after) {
    if (!before.has(name))
      result.push({ name, kind: "add", source: item.source })
  }
  return result.sort((a, b) => a.name.localeCompare(b.name))
}

function writeAtomic(path, text, mode, expected) {
  const temp = mkdtempSync(join(dirname(path), ".skills-sync-"))
  const file = join(temp, "next")
  try {
    writeFileSync(file, text, { mode, flag: "wx" })
    if (
      expected !== undefined &&
      (!lstatSync(path).isFile() || readFileSync(path, "utf8") !== expected)
    ) {
      throw new Error(
        "The skills manifest changed during capture; retry after reviewing it."
      )
    }
    renameSync(file, path)
  } finally {
    rmSync(temp, { recursive: true, force: true })
  }
}

export function syncSkills({
  livePath,
  manifestPath,
  statePath,
  apply = false,
  reset = false,
  log = console.log,
}) {
  mkdirSync(dirname(statePath), { recursive: true, mode: 0o700 })
  const lock = `${statePath}.lock`
  try {
    mkdirSync(lock, { mode: 0o700 })
  } catch (error) {
    if (error.code === "EEXIST") {
      throw new Error(`Capture is already running (lock: ${lock}).`)
    }
    throw error
  }
  try {
    const live = readLiveLock(livePath)
    const manifest = readManifest(manifestPath)
    const save = (repoSkills) =>
      writeAtomic(
        statePath,
        JSON.stringify(
          {
            version: 1,
            live: serializeSkillsMap(live.skills),
            manifest: serializeSkillsMap(repoSkills),
          },
          null,
          2
        ) + "\n",
        0o600
      )

    let baseline
    if (!reset) {
      try {
        baseline = JSON.parse(readFileSync(statePath, "utf8"))
      } catch (error) {
        if (error.code !== "ENOENT") {
          throw new Error(
            "Cannot read the skills sync baseline; review it before resetting."
          )
        }
      }
    }
    if (!baseline) {
      save(manifest.skills)
      log("Recorded skills sync baseline; no manifest changes made.")
      return
    }
    if (baseline.version !== 1) {
      throw new Error(
        "Unsupported skills sync baseline; review it before resetting."
      )
    }

    const delta = changes(manifestDeclarations(baseline.live), live.skills)
    if (!delta.length) return
    if (changes(manifestDeclarations(baseline.manifest), manifest.skills).length) {
      throw new Error(
        "The repo skills manifest changed independently. Review both lists before resetting the baseline."
      )
    }

    for (const { kind, name, source } of delta) {
      log(`${apply ? "Capture" : "Would capture"} ${kind}: ${name} (${source})`)
    }
    if (!apply) return

    const nextSkills = new Map(manifest.skills)
    for (const { name } of delta) {
      const updated = live.skills.get(name)
      if (updated) nextSkills.set(name, updated)
      else nextSkills.delete(name)
    }

    const nextSerialized = serializeSkillsMap(nextSkills)
    const nextData = { ...manifest.data, skills: nextSerialized }
    const nextText = JSON.stringify(nextData, null, 2) + "\n"
    if (nextText !== manifest.text) {
      writeAtomic(
        manifestPath,
        nextText,
        lstatSync(manifestPath).mode & 0o777,
        manifest.text
      )
    }
    save(nextSkills)
  } finally {
    rmSync(lock, { recursive: true, force: true })
  }
}

export function resolveLiveLockPath(home = homedir(), env = process.env) {
  if (env.XDG_STATE_HOME) {
    return join(env.XDG_STATE_HOME, "skills", ".skill-lock.json")
  }
  const xdgDefault = join(home, ".local", "state", "skills", ".skill-lock.json")
  if (existsSync(xdgDefault)) return xdgDefault
  const legacy = join(home, ".agents", ".skill-lock.json")
  if (existsSync(legacy)) return legacy
  return xdgDefault
}

function main() {
  const args = process.argv.slice(2)
  if (
    args.length > 1 ||
    (args.length && args[0] !== "--apply" && args[0] !== "--reset-baseline")
  ) {
    throw new Error("Usage: skills-sync.mjs [--apply | --reset-baseline]")
  }
  const home = homedir()
  const livePath = resolveLiveLockPath(home, process.env)
  const manifestPath = fileURLToPath(
    new URL("../config/skills/skills.json", import.meta.url)
  )
  const id = createHash("sha256")
    .update(`${livePath}\0${manifestPath}`)
    .digest("hex")
    .slice(0, 16)
  const statePath = join(
    process.env.XDG_STATE_HOME || join(home, ".local/state"),
    "dotfiles",
    `skills-sync-${id}.json`
  )
  syncSkills({
    livePath,
    manifestPath,
    statePath,
    reset: args[0] === "--reset-baseline",
    apply:
      args[0] === "--apply" ||
      (!args.length && process.env.SKILLS_SYNC_APPLY === "1"),
  })
}

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(resolve(process.argv[1])).href
) {
  try {
    main()
  } catch (error) {
    console.error(error.message)
    process.exitCode = 1
  }
}
