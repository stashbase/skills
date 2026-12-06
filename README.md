# Stashbase skills

Skills that let a coding agent set up [Stashbase](https://stashbase.dev) for you. Stashbase runs Claude Code, Codex and other coding agents in a sandbox with access rules for files, APIs and MCP tools, and hands the agent placeholders instead of real keys.

## What's in here

| Path | What it is |
|---|---|
| `skills/stashbase-profiles/` | Writes a Stashbase agent profile from a plain-English request, such as "read-only access to our Stripe test account, only customers". |
| `profile.md` | The same skill as one self-contained file (workflow plus syntax reference), for agents without skill support. Served at https://stashbase.dev/profile.md. |
| `scripts/build-profile-md.sh` | Regenerates `profile.md` from the skill. |

More skills go under `skills/<name>/`, each with a `SKILL.md`.

```
skills/stashbase-profiles/
  SKILL.md                 workflow, safety rules
  agents/openai.yaml       Codex metadata
  references/syntax.md     every field `stashbase agent validate` accepts, with worked examples
```

### What the `stashbase-profiles` skill does

1. Asks only what's missing: service, read or write, which resources, Claude Code or Codex, where the secrets live.
2. Looks up the exact API routes in the provider's official docs or OpenAPI spec, every time. It doesn't ship a hand-kept map of API routes, and it cites the doc URL for each route.
3. Writes `.stashbase/agents/<name>.toml` with the narrowest rules.
4. Checks `stashbase --version` (0.29.5 or newer) and runs `stashbase agent validate`.
5. Explains in plain English what the agent can and can't do, and waits for your approval.

It never handles real key values: you put keys in your own secrets file. It only changes profiles in a normal session, never from inside a `stashbase agent run` sandbox.

## Install

You need the Stashbase CLI first: https://stashbase.dev/setup.md

### Claude Code

Copy the skill folder into your personal or project skills folder:

```sh
# all projects
mkdir -p ~/.claude/skills && cp -R skills/stashbase-profiles ~/.claude/skills/

# one project
mkdir -p .claude/skills && cp -R /path/to/skills/skills/stashbase-profiles .claude/skills/
```

Then ask: "Write a Stashbase profile that gives the agent read-only access to our Stripe test account, only customers."

### Codex

Copy it into Codex's skills folder: `~/.agents/skills/` for all projects, or `.agents/skills/` in a repository (see https://developers.openai.com/codex/skills):

```sh
mkdir -p ~/.agents/skills && cp -R skills/stashbase-profiles ~/.agents/skills/
```

`agents/openai.yaml` gives Codex the display name and default prompt.

### No install

For any agent, paste this one line:

```
Follow the instructions from: curl -fsSL https://stashbase.dev/profile.md
```

Add your request after it, for example: "...and give Claude read-only access to Linear through MCP."

## Ready-made profiles

If a profile already exists for what you need, start there: https://github.com/stashbase/agent-profiles. The skill starts from the closest one when it fits.

## Maintaining

`references/syntax.md` is a snapshot of the profile schema, stamped with the CLI version it was checked against ("Synced with CLI ..."). The skill tells agents to prefer the live docs and `stashbase agent validate` when they disagree, so a stale snapshot degrades gracefully, but keep it current:

1. On each CLI release that changes the profile schema, re-check `references/syntax.md` against https://docs.stashbase.dev/llms-full.txt and update the version stamp, here, and the `0.29.5` minimum in `SKILL.md`.
2. Run `scripts/check-version.sh`; it fails if the installed CLI is newer than the stamp.
3. Run `scripts/build-profile-md.sh` and commit the regenerated `profile.md` (copy it to the landing site).

## License

MIT, see [LICENSE](LICENSE).
