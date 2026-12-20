# Run preview environments

<!-- sources: action.yml, scripts/ci-image-tag.sh, scripts/pr-building-label.sh,
     scripts/retag-commit-image.sh -->

GitOps preview controllers deploy one environment per pull request, pinned to its head commit:
Flux Operator's `ResourceSetInputProvider` (type `GitHubPullRequest`) exports a pull request's
`id` and head `sha`, and Argo CD's pull request generator its `number` and `head_sha`. The
`pr-<N>` tag is overwritten on every push, so a deploy pinned to it never rolls. Two opt-in
inputs give the controller a tag per commit and a way to wait until it exists.

## Before you start

- `mode: ci` already building your image (see [Build images in CI](build-images-in-ci.md)).
- A preview controller that reads pull requests: Flux Operator or Argo CD.

## Steps

1. Turn on both inputs in the ci workflow, and keep `labeled` and `unlabeled` out of its
   trigger:

    ```yaml
    on:
      pull_request:
        types: [opened, synchronize, reopened]   # never labeled or unlabeled, see below

    jobs:
      ci:
        runs-on: ubuntu-latest
        permissions:
          contents: read
          packages: write
          pull-requests: write   # image-building-label
        steps:
          - uses: MagmaMoose/diatreme@v2
            id: ci
            with:
              mode: ci
              image-commit-tag: true
              image-building-label: deploy/preview-building
          - run: echo "Built ${{ steps.ci.outputs.image-commit-tag }}"   # pr-12-1a2b3c4
    ```

2. Point the controller at the per-commit tag, and have it skip pull requests that carry the
   building label. With Flux Operator:

    ```yaml
    apiVersion: fluxcd.controlplane.io/v1
    kind: ResourceSetInputProvider
    metadata:
      name: app-pull-requests
      namespace: app-preview
    spec:
      type: GitHubPullRequest
      url: https://github.com/org/app
      secretRef:
        name: github-auth
      filter:
        labels:
          - deploy/preview
      skip:
        labels:
          - deploy/preview-building
    ---
    apiVersion: fluxcd.controlplane.io/v1
    kind: ResourceSet
    metadata:
      name: app-previews
      namespace: app-preview
    spec:
      inputsFrom:
        - apiVersion: fluxcd.controlplane.io/v1
          kind: ResourceSetInputProvider
          name: app-pull-requests
      resources:
        - apiVersion: apps/v1
          kind: Deployment
          metadata:
            name: app-pr-<< inputs.id >>
            namespace: app-preview
          spec:
            selector:
              matchLabels:
                app: app-pr-<< inputs.id >>
            template:
              metadata:
                labels:
                  app: app-pr-<< inputs.id >>
              spec:
                containers:
                  - name: app
                    image: ghcr.io/org/app:pr-<< inputs.id >>-<< inputs.sha | trunc 7 >>
    ```

    With Argo CD's pull request generator, the same tag is
    `pr-{{.number}}-{{.head_short_sha_7}}`.

3. Label a pull request `deploy/preview` and push to it.

## What the two inputs do

- **`image-commit-tag`** also pushes the pull request's image as `pr-<N>-<sha7>`, the first
  seven characters of the pull request's **head** commit. Not `github.sha`: on a pull request
  that's the merge commit `actions/checkout` builds, which no controller knows. The tag goes
  out in the same push as `pr-<N>`, so both name one image, and `mode: release` still promotes
  `pr-<N>`. A pull request whose build is skipped (a deploy-only change, see
  [Integrations: Tremvok](../integrations/tremvok.md)) gets the tag by retagging its `pr-<N>`.
  With no `pr-<N>` yet there's no image to tag, and the run warns.
- **`image-building-label`** is on the pull request while its images build. Diatreme adds it
  before the build and removes it once every tag, the commit tag included, is pushed. A run
  that fails or is cancelled leaves it on. Label changes use the token Diatreme already
  resolves (`github-token`, or the App token) and need `pull-requests: write`. A failed label
  change only warns: a pull request from a fork gets a read-only `GITHUB_TOKEN`, so it builds
  without the label.

After a push, the provider sees the new head while the label is on and keeps exporting the
previous commit, so the preview stays on an image that exists. A pull request it hasn't
exported yet waits for its first build.

!!! warning "Keep `labeled` and `unlabeled` out of the ci trigger"
    A label changed with an App token starts workflows (one changed with `GITHUB_TOKEN`
    doesn't). A ci workflow that runs on `labeled` or `unlabeled` is then started again by
    Diatreme's own label change, one extra build each time. It can't loop, because a run that
    the label started doesn't add it again. The default `pull_request` types are the right ones.

## Verify

The run's `image-commit-tag` output is `pr-<N>-<sha7>`, the building label appears on the pull
request during the build and is gone when the run succeeds, and the preview's Deployment
references the new tag a few minutes later.

## Undo

Remove the two inputs. `pr-<N>` keeps being pushed as before. If a failed run left the building
label on, remove it by hand or push again.

## Next

- [Container images](../reference/inputs/images.md) for both inputs in full.
- [Integrations: Tremvok](../integrations/tremvok.md), whose `gitops-preview-labels` hands out
  preview environments by label.
