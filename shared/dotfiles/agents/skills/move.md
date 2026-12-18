---
name: move
description: Move this Claude session to another machine (`/move thinkpad`) so it keeps running when this one goes offline. Moves the conversation, not code. Run only when the user asks; you may suggest it when they say they're leaving.
---

Move this session to the host the user named. The `claude-move` script does the move; your part is what it can't know.

1. Code stays behind. Check `git status` for files **you** changed in this session that are uncommitted here. Other sessions share this checkout, so ignore files you didn't touch, and never commit untracked files on your own. If any of yours are uncommitted, list them and ask the user: push them first, or move without them. Wait for the answer.
2. Note what will stop: background shell commands, Monitors, subagents, and watchers you started. Write it as one short sentence, such as "The CI watcher for !1234 and the unit log tail stopped." Leave it empty if nothing is running.
3. Run `claude-move <host> "<that sentence>"`. If it prints "Not moved:", show that line as it is and stop.
4. Otherwise, in one response: tell the user the last line it printed, then make your final tool call `claude stop <first 8 characters of $CLAUDE_CODE_SESSION_ID>` so this copy stops. If `claude agents --json` doesn't list this session (it's a foreground one), skip the stop and tell them to exit this copy instead.
