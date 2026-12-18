# Moves the Claude session this runs inside to another machine, so it keeps
# working when this one goes offline. The conversation moves; code does not,
# since it already travels through git or lives on a workspace. The move skill
# runs this; see shared/dotfiles/agents/skills/move.md.
host="${1:?usage: claude-move <host> [note for the moved session]}"
note="${2:-}"
id="${CLAUDE_CODE_SESSION_ID:?claude-move only works from inside a Claude session}"
here="$(hostname)"

on_host() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$host" "$@"; }
fail() { echo "Not moved: $*" >&2; exit 1; }

transcript=$(find "$HOME/.claude/projects" -maxdepth 2 -name "$id.jsonl" -print -quit)
[ -n "$transcript" ] || fail "can't find this session's conversation file."
project_dir=$(dirname "$transcript")
# The session's folder, not the shell's: Bash tool calls drift from it.
cwd=$(jq -rn 'first(inputs | select(.cwd) | .cwd)' "$transcript")

on_host true || fail "can't reach $host over SSH."
on_host test -d "$(printf %q "$cwd")" || fail "$cwd doesn't exist on $host."
on_host 'claude auth status >/dev/null' \
  || fail "Claude isn't signed in on $host. Run: ssh -t $host claude auth login"
# The conversation file's format is internal to Claude Code and changes between
# versions, so only a matching version can be trusted to resume it.
local_version=$(claude --version | cut -d' ' -f1)
# tail: the host's login banner comes first.
host_version=$(on_host claude --version | tail -1 | cut -d' ' -f1)
[ "$local_version" = "$host_version" ] \
  || fail "Claude is $local_version here but $host_version on $host. Rebuild both from nixos-config."

echo "Copying the conversation to $host..."
on_host mkdir -p "$(printf %q "$project_dir")"
rsync -a "$transcript" "$host:$project_dir/"
if [ -d "$project_dir/$id" ]; then rsync -a "$project_dir/$id/" "$host:$project_dir/$id/"; fi
if [ -n "${CLAUDE_JOB_DIR:-}" ]; then rsync -a --mkpath "$CLAUDE_JOB_DIR/" "$host:$CLAUDE_JOB_DIR/"; fi

# Memories are one fact per file, so keeping the newer copy of each rarely
# loses anything. Deleting one doesn't spread; delete it on both machines.
echo "Syncing Claude memories with $host..."
memory_only=(--update --prune-empty-dirs --include='*/' --include='*/memory/**' --exclude='*')
rsync -a "${memory_only[@]}" "$HOME/.claude/projects/" "$host:.claude/projects/"
rsync -a "${memory_only[@]}" "$host:.claude/projects/" "$HOME/.claude/projects/"

message="You were moved from $here to $host with /move. Your conversation came along; your code did not, so reach it through git or the machine it lives on, as before. Anything you had running on $here stopped. $note Restart what you still need, then carry on where you left off."
echo "Starting it on $host..."
started=$(on_host "cd $(printf %q "$cwd") && claude --resume $id --bg $(printf %q "$message")" 2>&1) || true
if grep -q "not trusted" <<<"$started"; then
  fail "$cwd isn't trusted on $host yet. Run: ssh -t $host 'cd $cwd && claude', accept the prompt, then /move again."
fi
on_host "claude agents --json | jq -e --arg id $id 'any(.[]; .sessionId == \$id)' >/dev/null" \
  || fail "it didn't start on $host. It said: $started"

echo "Moved to $host. Open it with: ssh -t $host claude attach ${id:0:8}"
