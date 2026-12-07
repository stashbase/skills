# Stashbase skills

Skills that let a coding agent set up [Stashbase](https://stashbase.dev) for you. Stashbase runs Claude Code, Codex and other coding agents in a sandbox with access rules for files, APIs and MCP tools, and hands the agent placeholders instead of real keys.

## Quick start

Follow the [Stashbase CLI installation instructions](https://docs.stashbase.dev/cli#installation), then add the skill:

```sh
npx skills add stashbase/skills
```

Ask your coding agent:

> Create a Stashbase agent profile that lets Codex read Stripe customers in test mode.

The skill drafts a TOML profile for Stripe customer lookups using your test credentials. It also gives you `stashbase agent policy test` and `stashbase agent explain` commands to check that customer lookups are allowed and refunds are blocked.

## What's in here

| Path | What it is |
|---|---|
| `skills/stashbase-profiles/` | Writes a Stashbase agent profile from a plain-English request, such as "read-only access to our Stripe test account, only customers". |
| `skills/stashbase-profile-audit/` | Checks an existing profile against the current Stashbase docs and the provider's API spec, and reports outdated syntax, renamed routes and rules broader than needed. Read-only. |
| `.claude-plugin/` | Makes this repo a Claude Code plugin marketplace, so the skills install with `claude plugin install`. |
| `profile.md` | The same skill as one file (workflow plus the small reference), for agents without skill support. Served at https://stashbase.dev/profile.md. |
| `scripts/build-profile-md.sh` | Regenerates `profile.md` from the skill. |

More skills go under `skills/<name>/`, each with a `SKILL.md`.

```
skills/stashbase-profiles/
  SKILL.md                 workflow, safety rules
  agents/openai.yaml       Codex metadata
  references/syntax.md     skeleton, pitfalls and worked examples (the schema itself comes from the docs)
```

### What the `stashbase-profiles` skill does

1. Asks only what's missing: service, read or write, which resources, Claude Code or Codex, where the secrets live.
2. Looks up the exact API routes in the provider's official docs or OpenAPI spec, every time. It doesn't ship a hand-kept map of API routes, and it cites the doc URL for each route.
3. Writes `.stashbase/agents/<name>.toml` with the narrowest rules.
4. Gives you the commands to check it (`stashbase --version`, `stashbase agent validate`, `policy test`, `explain`) and fixes whatever the output flags. The agent never runs `stashbase` itself, so it can't run `stashbase secrets` by accident.
5. Explains in plain English what the agent can and can't do, and waits for your approval.

It never handles real key values and never reads your secrets file. You create the file empty, run the checks, and add the key yourself after the setup session ends. It only changes profiles in a normal session, never from inside a `stashbase agent run` sandbox.

### What the `stashbase-profile-audit` skill does

1. Reads an existing `.stashbase/agents/<name>.toml` (never the secrets file).
2. Compares it with the current Stashbase docs and gives you `stashbase agent validate` and `policy test` commands to run.
3. Re-checks every API route, body field and MCP tool name against the provider's official OpenAPI spec or docs, and marks anything it can't source as unverified.
4. Flags rules broader than the profile's purpose: wildcards that match sub-resources, unneeded writes, missing `policy_tests`, missing secrets denies.
5. Reports a findings table with source URLs and proposes a diff. It edits nothing unless you ask.

Try: "Audit my `stripe-customers-read` Stashbase profile."

## Install

Install the skills using one of the options below. To validate and run the profiles it creates, [install the Stashbase CLI](https://docs.stashbase.dev/cli#installation).

### Claude Code

Install it as a plugin from this repo, which also gets you updates:

```sh
claude plugin marketplace add stashbase/skills
claude plugin install stashbase@stashbase
```

Or in one step inside a session (Claude Code 2.1.275 or later): `/plugin install stashbase --marketplace stashbase/skills`. Update later with `claude plugin update stashbase@stashbase`.

Or copy the skill folders yourself:

```sh
git clone https://github.com/stashbase/skills /tmp/stashbase-skills
# all projects
mkdir -p ~/.claude/skills && cp -R /tmp/stashbase-skills/skills/* ~/.claude/skills/
# one project
mkdir -p .claude/skills && cp -R /tmp/stashbase-skills/skills/* .claude/skills/
```

Then ask: "Write a Stashbase profile that gives the agent read-only access to our Stripe test account, only customers." As a plugin skill it is also available as `/stashbase:stashbase-profiles`.

### Codex

Ask Codex's built-in installer: "Use $skill-installer to install the skills in skills/ from github.com/stashbase/skills" (see https://developers.openai.com/codex/skills). Or copy them yourself into `~/.agents/skills/` for all projects, or `.agents/skills/` in a repository:

```sh
git clone https://github.com/stashbase/skills /tmp/stashbase-skills
mkdir -p ~/.agents/skills && cp -R /tmp/stashbase-skills/skills/* ~/.agents/skills/
```

`agents/openai.yaml` gives Codex the display name and default prompt.

### Any agent, with the skills CLI

```sh
npx skills add stashbase/skills
```

It lists the skill, asks which agents to install it for (Claude Code, Codex and others) and where, and copies it into each agent's skills folder.

### Other agents

Each skill is a plain `SKILL.md` folder (under `skills/`), so any agent that loads skills from a folder can use it. Agents that don't, use the one-liner below.

### No install

For any agent, paste this one line:

```
Follow the instructions from: curl -fsSL https://stashbase.dev/profile.md
```

Add your request after it, for example: "...and give Claude read-only access to Linear through MCP."

## Permissions while setting up a profile

The skill drafts a profile in your regular Claude Code or Codex session. During setup, you can use the agent’s native permissions to keep it from running `stashbase` commands. Run the validation commands yourself, then add your credentials after the setup session ends.

When you later launch the agent with `stashbase agent run`, Stashbase applies the profile’s rules for file access, API requests, and MCP tools. For credentials configured through Stashbase, the agent receives placeholders and the proxy supplies the real credentials only to requests the profile allows.

## Ready-made profiles

If a profile already exists for what you need, start there: https://github.com/stashbase/agent-profiles. The skill starts from the closest one when it fits.

## Maintaining

The skill keeps no copy of the profile schema. It tells the agent to read the current docs (https://docs.stashbase.dev/llms.txt, one `.mdx` page per topic) on every run, so schema changes only need a docs update. `references/syntax.md` holds just a small skeleton, pitfalls and worked examples; touch it only if a pitfall stops being true. After editing the skill, run `scripts/build-profile-md.sh` and commit the regenerated `profile.md` (copy it to the landing site).

## License

MIT, see [LICENSE](LICENSE).
