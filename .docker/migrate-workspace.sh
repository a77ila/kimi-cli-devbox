#!/usr/bin/env bash
# Migrate Kimi session metadata from the legacy /workspace mount to
# /workspace/<project-name>.  Kimi keys sessions by the full working-directory
# path (wd_<slug>_<sha256-prefix>), so without this step existing sessions
# would not appear under the renamed workspace.  Runs as root from
# entrypoint.sh before dropping privileges; entrypoint.sh chowns /home/kimi
# afterwards.
# TODO: remove this legacy /workspace migration and its entrypoint call in v0.6.0.
set -euo pipefail

PROJECT_NAME="${PROJECT_NAME:-}"
KIMI_CODE_HOME="${KIMI_CODE_HOME:-/home/kimi/.kimi-code}"

[[ -z "$PROJECT_NAME" ]] && exit 0
if [[ ! "$PROJECT_NAME" =~ ^[a-z0-9_-]+$ ]]; then
  echo "Error: invalid PROJECT_NAME '$PROJECT_NAME'" >&2
  exit 1
fi

OLD_WORKDIR="/workspace"
NEW_WORKDIR="${PROJECT_WORKDIR:-/workspace/$PROJECT_NAME}"
[[ "$OLD_WORKDIR" == "$NEW_WORKDIR" ]] && exit 0

[[ -d "$KIMI_CODE_HOME/sessions" ]] || exit 0

# Compute workspace keys with the same algorithm as Kimi Code (encodeWorkDirKey).
keys="$(node - "$OLD_WORKDIR" "$NEW_WORKDIR" <<'EOF'
const { createHash } = require("node:crypto");
const path = require("node:path");
function keyOf(workDir) {
  const normalized = workDir.replaceAll("\\", "/").replace(/\/+$/, "");
  const slug = path.basename(normalized).toLowerCase()
    .replaceAll(/[^a-z0-9._-]+/g, "-").replaceAll(/^-+|-+$/g, "")
    .slice(0, 40).replaceAll(/^-+|-+$/g, "") || "workspace";
  const hash = createHash("sha256").update(normalized).digest("hex").slice(0, 12);
  return "wd_" + slug + "_" + hash;
}
process.stdout.write(keyOf(process.argv[2]) + " " + keyOf(process.argv[3]));
EOF
)"
read -r OLD_KEY NEW_KEY <<< "$keys"

OLD_SESSIONS="$KIMI_CODE_HOME/sessions/$OLD_KEY"
NEW_SESSIONS="$KIMI_CODE_HOME/sessions/$NEW_KEY"

# Nothing left to migrate (fresh project or already migrated).
[[ -d "$OLD_SESSIONS" ]] || exit 0

STAMP="$(date -u +%Y-%m-%dT%H-%M-%S.%NZ)"
for meta in session_index.jsonl projects.json workspaces.json; do
  if [[ -f "$KIMI_CODE_HOME/$meta" ]]; then
    cp -p "$KIMI_CODE_HOME/$meta" "$KIMI_CODE_HOME/$meta.pre-workdir-migration-$STAMP.bak"
  fi
done

# Move sessions into the new bucket.  If Kimi already created the new bucket
# (e.g. the project was opened before the image was rebuilt), merge instead of
# skipping so no legacy session is left behind.
if [[ -d "$NEW_SESSIONS" ]]; then
  for entry in "$OLD_SESSIONS"/*; do
    [[ -e "$entry" ]] || continue
    base="$(basename "$entry")"
    if [[ -e "$NEW_SESSIONS/$base" ]]; then
      echo "Warning: session $base already exists in $NEW_SESSIONS; leaving original untouched." >&2
      continue
    fi
    mv "$entry" "$NEW_SESSIONS/$base"
  done
  rmdir "$OLD_SESSIONS" 2>/dev/null || true
else
  mv "$OLD_SESSIONS" "$NEW_SESSIONS"
fi

if [[ -f "$KIMI_CODE_HOME/file-history/$OLD_KEY" && ! -f "$KIMI_CODE_HOME/file-history/$NEW_KEY" ]]; then
  mv "$KIMI_CODE_HOME/file-history/$OLD_KEY" "$KIMI_CODE_HOME/file-history/$NEW_KEY"
fi
if [[ -f "$KIMI_CODE_HOME/workspace-trust/$OLD_KEY" ]]; then
  if [[ ! -f "$KIMI_CODE_HOME/workspace-trust/$NEW_KEY" ]]; then
    mv "$KIMI_CODE_HOME/workspace-trust/$OLD_KEY" "$KIMI_CODE_HOME/workspace-trust/$NEW_KEY"
  else
    rm -f "$KIMI_CODE_HOME/workspace-trust/$OLD_KEY"
  fi
fi

# Drop derived session scan cache so the next start re-indexes cleanly.
rm -rf "$KIMI_CODE_HOME/sessions/.index-cache"

KIMI_CODE_HOME="$KIMI_CODE_HOME" \
OLD_WORKDIR="$OLD_WORKDIR" \
NEW_WORKDIR="$NEW_WORKDIR" \
OLD_KEY="$OLD_KEY" \
NEW_KEY="$NEW_KEY" \
node <<'EOF'
const fs = require("node:fs");
const path = require("node:path");

const home = process.env.KIMI_CODE_HOME;
const oldRoot = process.env.OLD_WORKDIR;
const newRoot = process.env.NEW_WORKDIR;
const oldKey = process.env.OLD_KEY;
const newKey = process.env.NEW_KEY;
const newName = path.basename(newRoot);

function remapRoot(value) {
  if (typeof value !== "string") return value;
  if (value === oldRoot) return newRoot;
  if (value.startsWith(oldRoot + "/")) return newRoot + value.slice(oldRoot.length);
  return value;
}

function remapSessionDir(value) {
  if (typeof value !== "string") return value;
  return value.replace(`/sessions/${oldKey}/`, `/sessions/${newKey}/`);
}

function writeAtomic(file, content) {
  const tmp = `${file}.tmp-${process.pid}`;
  fs.writeFileSync(tmp, content);
  fs.renameSync(tmp, file);
}

let migratedCount = 0;

const indexFile = path.join(home, "session_index.jsonl");
if (fs.existsSync(indexFile)) {
  const out = [];
  for (const line of fs.readFileSync(indexFile, "utf8").split(/\r?\n/)) {
    if (line.trim() === "") continue;
    try {
      const entry = JSON.parse(line);
      if (typeof entry.workDir === "string" && typeof entry.sessionDir === "string") {
        const next = { ...entry, workDir: remapRoot(entry.workDir), sessionDir: remapSessionDir(entry.sessionDir) };
        if (next.sessionDir !== entry.sessionDir) migratedCount++;
        out.push(JSON.stringify(next));
      } else {
        out.push(line);
      }
    } catch {
      out.push(line);
    }
  }
  writeAtomic(indexFile, out.length > 0 ? out.join("\n") + "\n" : "");
}

const sessionsDir = path.join(home, "sessions", newKey);
for (const sessionId of fs.readdirSync(sessionsDir)) {
  const stateFile = path.join(sessionsDir, sessionId, "state.json");
  if (!fs.existsSync(stateFile)) continue;
  try {
    const state = JSON.parse(fs.readFileSync(stateFile, "utf8"));
    state.cwd = remapRoot(state.cwd);
    if (state.agents && typeof state.agents === "object") {
      for (const agent of Object.values(state.agents)) {
        if (agent && typeof agent.homedir === "string") agent.homedir = remapSessionDir(agent.homedir);
      }
    }
    writeAtomic(stateFile, JSON.stringify(state));
  } catch (err) {
    console.error(`Warning: could not update ${stateFile}: ${err.message}`);
  }
}

for (const [catalogFile, prop] of [["projects.json", "projects"], ["workspaces.json", "workspaces"]]) {
  const file = path.join(home, catalogFile);
  if (!fs.existsSync(file)) continue;
  try {
    const catalog = JSON.parse(fs.readFileSync(file, "utf8"));
    const entry = catalog?.[prop]?.[oldKey];
    if (!entry) continue;
    const nextEntry = { ...entry, root: remapRoot(entry.root), name: newName };
    catalog[prop][newKey] ??= nextEntry;
    delete catalog[prop][oldKey];
    writeAtomic(file, JSON.stringify(catalog));
  } catch (err) {
    console.error(`Warning: could not update ${file}: ${err.message}`);
  }
}

const oldHistoryFile = path.join(home, "file-history", oldKey);
const newHistoryFile = path.join(home, "file-history", newKey);
if (fs.existsSync(oldHistoryFile) && fs.existsSync(newHistoryFile)) {
  try {
    const byId = new Map();
    for (const doc of [JSON.parse(fs.readFileSync(newHistoryFile, "utf8")), JSON.parse(fs.readFileSync(oldHistoryFile, "utf8"))]) {
      for (const s of doc.sessions ?? []) {
        if (!s || typeof s.id !== "string") continue;
        const prev = byId.get(s.id);
        if (!prev || (s.touchedAt ?? 0) > (prev.touchedAt ?? 0)) byId.set(s.id, s);
      }
    }
    writeAtomic(newHistoryFile, JSON.stringify({ sessions: [...byId.values()] }));
    fs.unlinkSync(oldHistoryFile);
  } catch (err) {
    console.error(`Warning: could not merge file-history: ${err.message}`);
  }
}

const trustFile = path.join(home, "workspace-trust", newKey);
if (fs.existsSync(trustFile)) {
  try {
    const trust = JSON.parse(fs.readFileSync(trustFile, "utf8"));
    trust.root = remapRoot(trust.root);
    writeAtomic(trustFile, JSON.stringify(trust));
  } catch {
    // Leave an unreadable trust file for Kimi to recreate.
  }
}

console.log(`Migrated ${migratedCount} Kimi session(s) from ${oldRoot} to ${newRoot}.`);
EOF
