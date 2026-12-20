# Contributing

The authoritative contributor guide is [`AGENTS.md`](https://github.com/MagmaMoose/diatreme/blob/main/AGENTS.md)
at the repo root. This page is a short orientation; `AGENTS.md` has the full rules.

## Repository boundary

- Keep exactly **one** root action metadata file: `action.yml` (or `action.yaml`).
  CI fails otherwise.
- The worker is **self-contained** under `worker/`; its only runtime dependency is
  `jose`. Do not couple it to the action scripts or vendor code from the private
  `MagmaMoose/diatreme-pro` dashboard repo.

## Editing rules

- **Preserve action input names, output names, defaults, and behaviour** unless a
  breaking change is explicitly approved; every consumer pins to this contract.
- Keep `README.md` examples aligned with `action.yml`.
- Shell scripts must stay executable in Git (`git update-index --chmod=+x`).
- Never commit secrets, `.dev.vars`, build output, or caches.

## Local validation

Validate the surface you touched.

Action surface (repo root):

```bash
ruby -e 'require "yaml"; YAML.load_file("action.yml")'   # parse metadata
actionlint -color=false
shellcheck -S warning scripts/*.sh
bats tests/bats
```

!!! warning "macOS local bats quirk"
    Running `bats tests/bats` on macOS system Ruby (2.6) fails only `action-shell-syntax`,
    because `YAML.safe_load_file` isn't available there. CI runs the full suite green; it isn't
    a real failure.

New shell scripts must be executable in Git (`core.fileMode` is off here):

```bash
git update-index --chmod=+x scripts/<new-script>.sh
```

Python broker (`broker/`):

```bash
cd broker
pip install -e ".[dev]"
pytest
```

TypeScript Worker, the rollback target (`worker/`):

```bash
cd worker
npm ci
npm run check   # typecheck + vitest + wrangler dry-run
wrangler dev    # run locally against .dev.vars
```

Copy `worker/.dev.vars.example` to `worker/.dev.vars` (gitignored) for local secrets.

## CI gates

- `ci.yaml`: validates the action (actionlint, shellcheck, bats, a python-semantic-release
  pin smoke test) and the worker (typecheck and tests). It doesn't run the broker's `pytest`
  suite, so run that locally when you change `broker/`.
- `release.yaml`: dogfoods `uses: ./` to release the action and moves the floating
  major tag.
- `deploy-worker.yaml`: validates and deploys `worker/` to Cloudflare as the
  rollback target (not serving traffic).
- `security.yml`: the org [Chargate](integrations/chargate.md) security gate, and the source
  SBOM upload on pushes to `main`.
- `quality.yml`: the org [Brimyr](integrations/brimyr.md) patch-coverage check.
- `docs.yml`: builds this site strictly with the Tremvok docs action on every pull request
  that touches the docs, and publishes it to `docs.magmamoose.com/diatreme/` on pushes to
  `main`.
- `broker-smoke-aws.yml`: weekly end-to-end proof that both broker hostnames
  (served by the Python/Lambda broker) turn a real OIDC token into a working
  installation token.

`security.yml`, `quality.yml`, `docs.yml`, `mkdocs.base.yml` and `.markdownlint.jsonc` are
provisioned by [Caldrith](integrations/caldrith.md) from `MagmaMoose/admin`. Change them there;
a local edit is reconciled away.

## Docs

`./docs` is this published site. `.claude/*.md` is terse agent context and isn't published.

- Reference and architecture pages carry a `sources` HTML comment under the H1 listing the
  files they document, so staleness can be detected mechanically.
- The [Action reference](reference/action.md) and the input pages under `reference/inputs/`
  are generated from `action.yml`. Change the description in `action.yml`, then regenerate:

    ```bash
    python scripts/gen_action_reference.py
    python scripts/gen_action_reference.py --check   # fails if a page is stale
    ```

    A new input has to be added to a group in `GROUPS` in that script, or the generator stops.
- Keep the nav in `mkdocs.yml` in sync with the pages.

Build and lint the site the way the Docs check does:

```bash
uvx --with mkdocs-material mkdocs build --strict
npx --yes markdownlint-cli2 --config .markdownlint.jsonc "docs/**/*.md" "README.md"
```
