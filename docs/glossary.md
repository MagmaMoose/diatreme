# Glossary

Terms that appear in Diatreme's inputs, outputs, logs and errors.

**Action surface.** `action.yml` plus `scripts/*.sh`: the composite action that
runs on your runner. One of Diatreme's two halves.

**App installation token.** A short-lived credential GitHub issues to a GitHub
App for one repository it's installed on. What `/token` returns, and what the
release then authenticates with. Starts with `ghs_`.

**Auth mode.** How the action gets a token. `public-app` (the default) exchanges
an OIDC token at the broker. `github-token` uses a token you supply.
`private-app` mints from your own App's ID and key. `auto` picks `private-app` when
`app-id` and `app-private-key` are set, otherwise `github-token`. See
[Set up permissions and auth](setup.md).

**BBD (branch-based development).** `deployment-model: bbd`: the environment of a release
comes from the branch it runs on, through `branch-map`. See
[How versions and environments are decided](versioning.md).

**Broker surface.** Diatreme's other half: the code behind the broker. The
production deployment is the Python/Lambda broker in `broker/` running on AWS
Lambda. The TypeScript Cloudflare Worker in `worker/` serves as the code of
record and rollback target, but is not currently serving any hostname.

**Broker.** The hosted GitHub App backend the action calls to exchange an OIDC
token for an App installation token. Also called the token broker.

**cosign.** Sigstore's signing tool. With `image-sign`, Diatreme signs released images with it
in keyless mode, using the job's OIDC identity rather than a stored key.

**CycloneDX.** A standard SBOM format. Diatreme's image scan writes one with Trivy.

**DefectDojo.** A vulnerability management server. Diatreme imports a released image's Trivy
findings into it, in engagement `Diatreme image scan` by default.

**Dependency-Track.** A server that tracks the components in each SBOM it's sent and the known
vulnerabilities in them. Diatreme uploads each released image's SBOM as project
`<owner>/<image> (image)`.

**Deploy PR.** A pull request that deploys a release by moving image tags in a GitOps overlay,
opened by Tremvok's `gitops-pr` target. `deploy-paths` tells Diatreme which directories those
pull requests write, so it neither builds an image for them nor releases their merge.

**Deployment model.** How a release run picks its environment: `tbd`, `bbd` or `tbd-pr`. Set
by `deployment-model`.

**`diatreme` check.** The check-run context of the release job in the shared release workflow
(the job is named `diatreme`). Repositories can require it on pull requests.

**Environment.** One entry of `environments`, the promotion order (default
`["dev", "staging", "prod"]`). The last entry is production and gets stable versions; every
other environment gets prereleases.

**Fallback broker.** The secondary hostname the action retries when the primary
is unreachable or returns 5xx. Never tried on 4xx, because a rejected token is
an answer, not an outage.

**Floating major tag.** `@v2`. Force-updated to the newest stable release of
that major after every release. Convenient, and it moves under you.

**GitOps overlay.** A directory, usually a kustomize overlay such as `k8s/overlays/prd`, that a
controller like Flux or Argo CD applies to a cluster. Changing the image tag in it deploys.

**House tool.** One of the Magma Moose tools other repositories consume: Diatreme, Tremvok,
Chargate, Brimyr, Ponvara, Caldrith, Draventis and Nievah. See
[Integrations](integrations/index.md).

**JWKS.** JSON Web Key Set: the public keys an issuer publishes so anyone can
verify tokens it signed. The broker fetches GitHub's, caches it, and keeps a
last-known-good snapshot.

**kid.** Key ID. The field in a token's header naming which key from the JWKS
signed it. `kid_not_found` means the broker's cached key set didn't contain it.

**Merge-back.** The pull request that merges a release branch into the main
line after a stable release from it, so its hotfixes reach every later
release. Diatreme opens it from a `merge-back/release-X.Y.Z` branch rather than
from the release branch, which therefore never receives commits from the main
line. See [Releasing from release branches](how-to/release-from-release-branches.md).

**OIDC token.** The short-lived JWT a GitHub Actions job can mint about itself,
carrying claims like `repository`, `ref` and `sha`. Requires `id-token: write`.
Proof of which repository is asking, and the input to `/token`.

**`pr-<N>` image.** The image `mode: ci` pushes for pull request number `<N>`. Every push to
the pull request overwrites it, and `mode: release` promotes the one from the merged pull
request.

**Prerelease identifier.** The suffix a non-production environment's versions carry, set by
`prerelease-identifiers`: `rc` in `1.3.0-rc.1`.

**Promotion PR.** Under `deployment-model: tbd-pr`, the pull request that moves a prerelease to
the next environment, from a `promote/<environment>/<version>` branch. Merging it is the
promotion.

**Promotion.** Retagging an already-built image as a release version instead of
rebuilding it. Two kinds. On an ordinary release Diatreme promotes the `pr-<N>`
image, verifies its provenance labels against the release commit first, and
rebuilds rather than promoting anything stale. With `promote-from` you name a
prerelease tag and that exact build becomes the stable version: the git tag
lands on the prerelease's commit and records where it came from, and a retag
that cannot be done fails the run instead of rebuilding. See
[Promoting a release candidate to stable](how-to/promote-a-release-candidate.md).

**Provenance labels.** Metadata stamped onto an image at CI build time recording
which commit it came from. What makes promotion verifiable.

**Reason.** The coarse, non-sensitive string the broker returns alongside
`error` on a verification failure, naming which check failed. See
[Errors](reference/errors.md).

**Release line.** A release branch named after a version (`release/1.4.0`)
and every version cut from it: candidates of 1.4.0 until it ships, then 1.4.1,
1.4.2 for its hotfixes. With `release-branch-versioning: branch` the line's
name is the version source, not a versioning backend.

**SBOM.** Software Bill of Materials. Diatreme produces one in CycloneDX format
during image scanning and routes it to Dependency-Track.

**SLSA provenance.** A signed statement of how and from what an artifact was built. With
`image-sign`, Diatreme attaches one to each released image as a GitHub artifact attestation.

**Snapshot (JWKS).** A copy of the last key set that successfully verified a
token, kept so the broker can still verify when an issuer's key endpoint is
unreachable. Refused once it's over 24 hours old.

**TBD (trunk-based development).** `deployment-model: tbd`, the default: every run names its
environment with `environment`. `tbd-pr` adds promotion PRs between environments.

**Trivy.** The open source scanner Diatreme runs on images, for vulnerabilities, secrets and
misconfigurations, and to write the SBOM.

**Versioning backend.** The tool that decides the next version number:
`semantic-release-python`, `semantic-release-npm`, `gitversion` or
`release-please`. Detected from repository markers when `versioning-tool` is
`auto`.
