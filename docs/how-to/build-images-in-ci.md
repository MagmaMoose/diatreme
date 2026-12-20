# Build images in CI

<!-- sources: action.yml, scripts/ci-image-tag.sh, scripts/build-image-dockerfile.sh,
     scripts/resolve-image-name.sh -->

`mode: ci` builds your container image and pushes it, so the build is proven before a pull
request merges and `mode: release` has a tested image to promote. This page covers how Diatreme
decides what to build and how it tags the result.

## Before you start

- A `docker-bake.hcl` (or `docker-bake.json`) or a `Dockerfile` in the repository.
- A job with `packages: write` to push to `ghcr.io`, or `registry`, `registry-username` and
  `registry-password` for another registry.

## Build on every pull request

```yaml
on:
  pull_request:

jobs:
  ci:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write
    steps:
      - uses: MagmaMoose/diatreme@v2
        id: ci
        with:
          mode: ci
          image_name: my-app
      - run: echo "Built ${{ steps.ci.outputs.image-tag }}"   # pr-12
```

The image goes to `<registry>/<owner>/<image_name>:pr-<N>`. Each push to the pull request
overwrites `pr-<N>`, and `mode: release` promotes the `pr-<N>` of the pull request that was
merged.

## How Diatreme decides what to build

You don't choose a builder. Diatreme looks at the files:

1. **A bake file is present** (`docker-bake.hcl`, or `docker-bake.json` when `bake_file` is
   left at its default): it builds with `docker buildx bake`. Use this for several targets,
   tag templating, default platforms, or the same build locally and in CI.
2. **No bake file, but a `dockerfile` is present**: it runs
   `docker buildx build -f <dockerfile> .`, with the same settings it passes to bake:
   `platforms`, the computed `${registry}/${image_name}:${version}` tags (plus `:latest` on
   stable releases), provenance labels, the GitHub Actions cache, the `build-github-token`
   build secret, and `--push`. It also writes a workflow warning so you can see the fallback
   in the run summary.
3. **Neither**: no image is built, and versioning-only runs carry on.

On the Dockerfile path with no `image_name`, the image is named after the repository
(lowercased). On the bake path with no `image_name`, Diatreme runs `docker buildx bake --print`
and takes the name from the first target's tag.

!!! note "Multi-arch on the Dockerfile path"
    A plain Dockerfile has nowhere to declare default platforms, so with `platforms` empty the
    fallback builds for the builder's default architecture only. Set
    `platforms: linux/amd64,linux/arm64` for a multi-arch manifest, as bake would. For more
    than one image, use a `docker-bake.hcl`.

## Build a branch without a pull request

`mode: ci` also runs on a push or a dispatch. There's no pull request number then, so the tag is
built from the branch, the commit and the commit's time, and comes back as the `image-tag`
output:

```yaml
on:
  push:
    branches: [test]

jobs:
  build:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write
    steps:
      - uses: MagmaMoose/diatreme@v2
        id: ci
        with:
          mode: ci
      - run: echo "Built ${{ steps.ci.outputs.image-tag }}"   # test-1a2b3c4-1760000000
```

- **One tag per commit.** A deploy that moves to it rolls out, and the tag says which commit is
  running. A re-run of the same commit pushes the same tag.
- **Sortable.** The last field is the commit time in Unix seconds, so image automation can pick
  a branch's newest build. With Flux:
  `filterTags: {pattern: '^test-[a-f0-9]+-(?P<ts>[0-9]+)$', extract: '$ts'}` and
  `policy: {numerical: {order: asc}}`.
- **For test environments, not releases.** `mode: release` promotes `pr-<N>` images and
  rebuilds anything else, so a branch build never ships by itself.
- The branch part is lowercased, `/` and anything else a tag can't hold become `-`, and it's
  cut to fit Docker's 128 characters: `feature/123-Search` becomes
  `feature-123-search-1a2b3c4-1760000000`.

`version-override` still names the image when it's set, on any event.

## Verify

The run's job summary has an **Image** row with the reference it pushed, and
`steps.<id>.outputs.image-tag` holds the tag. Pull it to be sure:

```bash
docker pull ghcr.io/<owner>/my-app:pr-12
```

## Undo

`mode: ci` only pushes tags. Delete a tag you don't want from the package's page in GitHub
Packages, or with your registry's own tooling. Remove the step to stop building.

## Troubleshooting

- No image was built: check the run for the bake or Dockerfile detection. With neither file
  present, `mode: ci` skips the build on purpose.
- A bake file that yields no tags is an error: Diatreme won't guess an image name.
- More failures are in [Errors](../reference/errors.md). Every image input is on
  [Container images](../reference/inputs/images.md).

## Next

- [Run preview environments](preview-environments.md) for a tag per pull request commit.
- [Scan and sign images](scan-and-sign-images.md) for Trivy, SBOMs and cosign.
