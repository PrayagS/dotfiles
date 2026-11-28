import assert from "node:assert/strict"
import {
  existsSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import test from "node:test"
import { syncSkills } from "./skills-sync.mjs"

function lockEntry(source, extra = {}) {
  return {
    source,
    sourceType: "github",
    sourceUrl: `https://github.com/${source}.git`,
    skillFolderHash: "abc123",
    installedAt: "2026-05-09T19:33:02.531Z",
    updatedAt: "2026-11-27T08:47:58.954Z",
    ...extra,
  }
}

function fixture(t, liveSkills, manifest) {
  const dir = mkdtempSync(join(tmpdir(), "skills-sync-test-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const livePath = join(dir, ".skill-lock.json")
  const manifestPath = join(dir, "skills.json")
  const statePath = join(dir, "private", "baseline.json")
  const set = (path, value) =>
    writeFileSync(path, JSON.stringify(value, null, 2) + "\n")
  const get = (path) => JSON.parse(readFileSync(path, "utf8"))
  set(livePath, { version: 3, skills: liveSkills, dismissed: {} })
  set(manifestPath, manifest)
  const log = []
  const sync = (options = {}) =>
    syncSkills({
      livePath,
      manifestPath,
      statePath,
      log: (value) => log.push(value),
      ...options,
    })
  return {
    livePath,
    manifestPath,
    statePath,
    log,
    sync,
    writeLive: (skills, extra = {}) =>
      set(livePath, { version: 3, skills, ...extra }),
    writeManifest: (obj) => set(manifestPath, obj),
    readManifest: () => get(manifestPath),
  }
}

test("first run establishes a private baseline without inferring deletions or capturing local skills", (t) => {
  const manifest = {
    agents: ["pi", "claude-code"],
    skills: {
      "owner/repo": ["here", "not-installed-here"],
    },
  }
  const f = fixture(
    t,
    {
      here: lockEntry("owner/repo"),
      local: {
        source: "/Users/me/local-skill",
        sourceType: "local",
      },
    },
    manifest
  )
  f.sync({ apply: true })
  assert.deepEqual(f.readManifest(), manifest)
  assert.deepEqual(JSON.parse(readFileSync(f.statePath, "utf8")).live, {
    "owner/repo": ["here"],
  })
  assert.equal(statSync(f.statePath).mode & 0o777, 0o600)
  assert.match(f.log[0], /baseline/)
})

test("ephemeral lockfile updates (hashes, commits, timestamps) produce no changes", (t) => {
  const manifest = {
    agents: ["pi"],
    skills: { "owner/repo": ["skill-a"] },
  }
  const f = fixture(t, { "skill-a": lockEntry("owner/repo") }, manifest)
  f.sync()
  const countBefore = f.log.length
  f.writeLive(
    {
      "skill-a": lockEntry("owner/repo", {
        skillFolderHash: "def456",
        commit: "9c9560a870fd490b0e1a847f2c8401a50e2d931d",
        updatedAt: "2026-12-01T00:00:00.000Z",
      }),
    },
    { dismissed: { findSkillsPrompt: true }, lastSelectedAgents: ["pi", "codex"] }
  )
  f.sync({ apply: true })
  assert.equal(f.log.length, countBefore)
  assert.deepEqual(f.readManifest(), manifest)
})

test("reports and captures only observed skill changes while preserving agents and repo-only skills", (t) => {
  const before = {
    agents: ["pi", "codex"],
    skills: {
      "owner/a": ["keep", "remove-me", "repo-only"],
      "owner/old": ["moved"],
    },
  }
  const f = fixture(
    t,
    {
      keep: lockEntry("owner/a"),
      "remove-me": lockEntry("owner/a"),
      moved: lockEntry("owner/old"),
    },
    before
  )
  f.sync()
  f.writeLive({
    keep: lockEntry("owner/a"),
    moved: lockEntry("owner/new"),
    added: lockEntry("owner/b"),
    renamed: lockEntry("owner/b", { skillName: "original-name" }),
    "local-only": { source: "~/dev/my-skill", sourceType: "local" },
  })
  f.sync()
  assert.deepEqual(f.readManifest(), before)
  assert.deepEqual(f.log.slice(1), [
    "Would capture add: added (owner/b)",
    "Would capture update: moved (owner/new)",
    "Would capture remove: remove-me (owner/a)",
    "Would capture add: renamed (owner/b)",
  ])

  f.sync({ apply: true })
  assert.deepEqual(f.readManifest(), {
    agents: ["pi", "codex"],
    skills: {
      "owner/a": ["keep", "repo-only"],
      "owner/b": ["added", { name: "renamed", skillName: "original-name" }],
      "owner/new": ["moved"],
    },
  })

  const size = f.log.length
  f.sync({ apply: true })
  assert.equal(f.log.length, size)
})

test("an independent repo skills edit blocks capture; resetting accepts it without copying", (t) => {
  const f = fixture(
    t,
    { base: lockEntry("owner/a") },
    { agents: ["pi"], skills: { "owner/a": ["base"] } }
  )
  f.sync()
  f.writeLive({
    base: lockEntry("owner/a"),
    live: lockEntry("owner/a"),
  })
  const repo = { agents: ["pi"], skills: { "owner/a": ["base", "repo"] } }
  f.writeManifest(repo)
  assert.throws(() => f.sync({ apply: true }), /changed independently/)
  assert.deepEqual(f.readManifest(), repo)
  f.sync({ reset: true })
  f.sync({ apply: true })
  assert.deepEqual(f.readManifest(), repo)
})

test("a repo edit outside skills (e.g. agents) survives capture", (t) => {
  const f = fixture(t, {}, { agents: ["pi"], skills: {} })
  f.sync()
  f.writeLive({ fresh: lockEntry("owner/repo") })
  f.writeManifest({ agents: ["pi", "zed"], skills: {} })
  f.sync({ apply: true })
  assert.deepEqual(f.readManifest(), {
    agents: ["pi", "zed"],
    skills: { "owner/repo": ["fresh"] },
  })
})

test("invalid JSON, missing skills object, or unsupported lock version do not capture", (t) => {
  const f = fixture(t, {}, { agents: ["pi"], skills: {} })
  f.sync()
  writeFileSync(f.livePath, '{"skills":')
  assert.throws(() => f.sync({ apply: true }), /Invalid JSON/)
  writeFileSync(f.livePath, JSON.stringify({ version: 2, skills: {} }))
  assert.throws(() => f.sync({ apply: true }), /Unsupported skills lockfile version/)
  writeFileSync(f.livePath, JSON.stringify({ version: 3 }))
  assert.throws(() => f.sync({ apply: true }), /explicit skills object/)
  assert.deepEqual(f.readManifest(), { agents: ["pi"], skills: {} })
})

test("a symlinked live lockfile is rejected before any baseline is written", (t) => {
  const f = fixture(t, {}, { agents: ["pi"], skills: {} })
  rmSync(f.livePath)
  symlinkSync(f.manifestPath, f.livePath)
  assert.throws(
    () => f.sync({ apply: true }),
    /Expected a regular lockfile/
  )
  assert.equal(existsSync(f.statePath), false)
})
