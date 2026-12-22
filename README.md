# entire — a sandbox kit mixin for Entire

A [sandbox kit](https://github.com/docker/sandbox-kit-spec) (`kind: mixin`) that adds
[Entire](https://docs.entire.com) to any agent sandbox:

- the `entire` and `git-remote-entire` binaries, pinned and checksum-verified
- the [entireio/skills](https://github.com/entireio/skills) bundle (explain, what-happened,
  search, recall, replay, review, teach, session-handoff, session-to-skill,
  session-crosslink, address-findings, using-entire), pinned by commit, exposed through
  `agent-skill@1` so the agent kit's `agent-skills@1` directory picks them up
- read-only access to Entire's API, using a login that stays on your host (optional)
- on startup, `entire enable --yes --local --agent <agent>` in the workspace repository
- agent context describing all of the above

## Use

The kit is published for `linux/amd64` and `linux/arm64`. Layer it onto an agent kit, from the
project directory you want to mount:

```sh
sbx run claude --kit ghcr.io/mathieu-benoit/sbx-entire:latest .
```

Or from a clone of this repository: `sbx run claude --kit <path-to-clone> .`

Entire records sessions of an agent, so pair it with one (for example `claude-mixin` on a
shell base). Skills are optional capabilities: they land only where an agent kit declares
`agent-skills@1`.

## Args

| Arg | Default | Meaning |
|---|---|---|
| `version` | `0.14.1` | Entire CLI release (stable). Drives the download, `provides` and the tag. |
| `skillsRef` | pinned commit | `entireio/skills` commit to bundle. |
| `enable` | `auto` | `auto` runs `entire enable` at startup; `off` installs only. |
| `agent` | `claude-code` | Agent to install hooks for (`claude-code`, `codex`, `opencode`, `cursor`, `copilot-cli`, `factoryai-droid`, `pi`, `antigravity`). |
| `telemetry` | `false` | Entire's anonymous usage analytics. |
| `context_delivery` | `progressive` | How the agent reads this kit's guidance. |

Pass them with `--kit-arg`, or a `kits[]` entry's `args` in `sbxenv.yaml`.

## What `enable` changes in your repository

With `enable: auto`, startup runs in `$WORKSPACE_DIR` — usually your real checkout — and
changes it:

- git hooks in `.git/hooks` (`prepare-commit-msg`, `commit-msg`, `post-commit`,
  `post-rewrite`, `pre-push`)
- the agent's hooks, e.g. `.claude/settings.json`
- `.entire/`, with settings in `settings.local.json` (`--local`), which Entire git-ignores

The agent's hook file and `.entire/.gitignore` are not ignored, so `git status` shows them as
new or modified files. Commit them to share the setup, or leave them out.

It is skipped outside a git repository (`entire enable --yes` would otherwise `git init` and
commit). Re-running is idempotent.

By default Entire's `pre-push` hook uploads checkpoints, which contain agent transcripts, to
the remote you push to. Review that before enabling on a public repository; see
`entire configure --checkpoint-push-policy manual` or `--skip-push-sessions`. The kit
doesn't open egress to your git remote — that comes from the rest of the composition.

## Connect your Entire account (optional)

Recording checkpoints and explaining local ones needs no account. `entire search`, `activity`,
`recap` and `dispatch` do, for repositories published to Entire.

**Don't log in inside the sandbox.** The agent could read the token there, so the kit blocks it. Log
in on your host instead, and let the sandbox proxy add the token to requests:

1. On the host, [install Entire](https://docs.entire.com/installation) and run `entire login`.
2. Run `entire auth status` to see your login server: `us.auth.entire.io` or `eu.auth.entire.io`.
3. Store the token source, with the placeholder for that server:

   ```sh
   sbx secret set-custom --env ENTIRE_TOKEN --header Authorization \
     --host '*.auth.entire.io' --host '*.api.entire.io' \
     --command 'entire auth token' --refresh 5m \
     --placeholder '<placeholder>'
   ```

   Placeholder for `us.auth.entire.io`:

   ```text
   eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJodHRwczovL3VzLmF1dGguZW50aXJlLmlvIiwiYXVkIjoiaHR0cHM6Ly91cy5hdXRoLmVudGlyZS5pbyIsInN1YiI6InNieC1wbGFjZWhvbGRlciIsImhhbmRsZSI6InNieC1wbGFjZWhvbGRlciIsImhvbWVfanVyaXNkaWN0aW9uIjoidXMiLCJleHAiOjQxMDI0NDQ4MDB9.c2J4LXBsYWNlaG9sZGVyLW5vdC1hLXRva2Vu
   ```

   Placeholder for `eu.auth.entire.io`:

   ```text
   eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJodHRwczovL2V1LmF1dGguZW50aXJlLmlvIiwiYXVkIjoiaHR0cHM6Ly9ldS5hdXRoLmVudGlyZS5pbyIsInN1YiI6InNieC1wbGFjZWhvbGRlciIsImhhbmRsZSI6InNieC1wbGFjZWhvbGRlciIsImhvbWVfanVyaXNkaWN0aW9uIjoiZXUiLCJleHAiOjQxMDI0NDQ4MDB9.c2J4LXBsYWNlaG9sZGVyLW5vdC1hLXRva2Vu
   ```

The placeholders are not secrets. Entire only accepts a token shaped like a JWT, so each one is a
made-up JWT that names the server and carries no valid signature. The secret applies to all your
sandboxes; add `--sandbox <name>` to limit it to one.

What this protects, and what it doesn't:

- The agent can't read or copy the token. It only sees the placeholder.
- The agent **can still use it**: it can read whatever your account can read on Entire, including
  sessions from your other repositories, and create dispatches.
- Everything else is refused by the kit's network policy, including creating service account secrets.
  Skills that write to Entire, such as `address-findings`, can't finish their changes. Another kit
  that opens Entire's hosts would widen this.
- Only the US and EU servers are covered. `entire://` git remotes are not supported.

## Build and verify

```sh
docker buildx create --name kit-builder --driver docker-container --bootstrap   # once
docker buildx build --builder kit-builder . -f entire.yaml --output type=cacheonly   # validate + build
docker buildx build --builder kit-builder . -f entire.yaml -t entire:0.14.1 \
  --output type=oci,dest=layout,tar=false
kit-tck validate --layout layout 0.14.1
```

The [`publish-kit`](.github/workflows/publish-kit.yaml) workflow builds the kit for both platforms and
checks it with `kit-tck` on every pull request that changes it, and publishes `:latest` when the
change reaches `main`.
