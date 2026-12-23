# secure-containerisation

Hardened, digest-pinned container images for AI coding agents.

## Quick start

Images are published to the GitHub Container Registry (GHCR). Pull and run the `latest` tag with the hardening flags:

```sh
docker pull ghcr.io/jubblin/secure-containerisation/termic:latest

docker run --rm -it \
  --cap-drop=ALL \
  --security-opt=no-new-privileges:true \
  --read-only \
  --tmpfs /tmp \
  ghcr.io/jubblin/secure-containerisation/termic:latest
```

`latest` moves with every build of `main`. To pin a reproducible image, use a commit-SHA tag instead (`termic:<commit-sha>`); find them on the [GHCR packages page](https://github.com/Jubblin?tab=packages&repo_name=secure-containerisation).

What the flags do:

- `--cap-drop=ALL` removes all Linux capabilities (the kernel privileges root normally has).
- `--security-opt=no-new-privileges:true` stops processes gaining privileges, for example through setuid binaries.
- `--read-only` mounts the container's root filesystem read-only.
- `--tmpfs /tmp` gives the container a writable, in-memory `/tmp`.

With `--read-only`, agents cannot save config or work files. Mount a volume for any path they need to write, for example `-v "$PWD":/workspace`.

To build locally instead of pulling:

```sh
docker build -t termic -f builds/termic/Containerfile builds/termic
```

Then run `termic` with the same flags.

## What this repo is

Each image adds tools (mostly AI coding agents) on a base image pinned by `sha256` digest, so the same build input always gives the same base. CI builds every image for amd64 and arm64 (`hermes-agent` for amd64 only) and publishes it to GHCR. Renovate keeps the pinned digests up to date.

## Layout

| Path | Purpose |
| --- | --- |
| `builds/<name>/Containerfile` | An image that CI builds and publishes automatically. |
| `.github/workflows/build-containers.yml` | The build and publish workflow. |
| `renovate.json` | Renovate dependency-update config. |

## Images

| Image | Base | Contents |
| --- | --- | --- |
| `hermes-agent` | `nousresearch/hermes-agent` | Nous Research hermes-agent, plus `unzip`, Bitwarden CLI (`@bitwarden/cli`), Claude Code and `rtk`. Runs as user `hermes`. |
| `termic` | `node` (current LTS, Debian) | Sandbox with `git`, `ripgrep`, `gh`, `glab`, and the agents Claude Code, Codex, Copilot, opencode, grok, antigravity, pi and muse. Working directory `/workspace`. No `USER` is set, so plain `docker run` runs as root; termic runs it as your uid (`--user "$(id -u):$(id -g)"`), and `/root` (`HOME`, where agents keep config) is world-writable for that. |
| `base-actions-runner` | `ghcr.io/actions/actions-runner` | The official GitHub Actions runner plus `gh`, Node.js 22 and Chromium (`jq` is already in the base). Chromium usually needs `--no-sandbox` inside a container. Runs as user `runner`. The runner is not configured or registered; do that yourself. |
| `runner-example` | `base-actions-runner` | Example child image: adds `tree`. Runs as user `runner`. |
| `precommit` | `python` (3.15 slim) | `git`, `pre-commit` and `yamlfmt`. Runs `pre-commit run --all-files` in `/src`; mount your repository there. No `USER` is set, so it runs as root. |

In `termic` the agents are not version-pinned; each build installs the latest release. `glab` and muse are optional: if their install fails, the build still succeeds without them.

## CI and tags

The workflow [`build-containers.yml`](.github/workflows/build-containers.yml):

1. Finds the changed `builds/*/` directories that contain a `Containerfile` (all of them if the workflow changed), and scans each one. An image that fails its scan is not built or published; a failed parent blocks its children.
2. Builds each one for `linux/amd64` and `linux/arm64`, except `hermes-agent`, which is `linux/amd64` only. Parents build first, then their [child images](#adding-a-child-image).
3. On push and manual runs, pushes `ghcr.io/jubblin/secure-containerisation/<dir>:<git-sha>` for every branch.
4. On `main` only, also moves `<dir>:latest` to that build. Other branches never touch `latest`.
5. On pull requests to `main`, builds only and pushes nothing.

A manual run takes an optional `image` input: empty builds everything, a parent name builds it and all its children, a child name builds it and its parent.

## Building locally

```sh
docker build -t <name> -f builds/<name>/Containerfile builds/<name>
```

`termic` takes a build argument to re-fetch its unpinned agents without re-running the slower base and apt layers. Change the value to force a refresh:

```sh
docker build -t termic --build-arg TERMIC_AGENT_REFRESH=$(date +%s) \
  -f builds/termic/Containerfile builds/termic
```

## Runtime hardening

Some protections cannot be set in a Containerfile. Apply them at `docker run`, or in your orchestrator's pod or container security context:

```sh
--cap-drop=ALL --security-opt=no-new-privileges:true --read-only --tmpfs /tmp
```

## Adding an image

1. Create `builds/<name>/Containerfile`. CI picks it up with no workflow change.
2. Pin the base image by digest: `FROM image@sha256:<digest>`.
3. Where you can, run as a non-root user, pin package versions and verify downloaded installers.

## Adding a child image

A child is built on top of another image in this repo, from the parent built in the same run.

1. Create `builds/<child>/Containerfile` with exactly these two lines before your own steps:

   ```dockerfile
   ARG BASE=ghcr.io/jubblin/secure-containerisation/<parent>:latest
   FROM ${BASE}
   ```

2. Do not reference `ghcr.io/jubblin/secure-containerisation/` anywhere else. The parent must exist and must not be a child itself. CI fails otherwise.
3. The child gets the parent's platforms.

The default lets `docker build` work locally, using the published parent.

Changing a child rebuilds only it and its parent. Changing a parent rebuilds all its children. If one child fails, the parent and the other children are still published.

## Dependency updates

[Renovate](https://docs.renovatebot.com/) opens pull requests that bump the pinned base-image digests. Its config is in `renovate.json`.
