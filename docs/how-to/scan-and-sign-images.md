# Scan and sign images

<!-- sources: action.yml, scripts/scan-image.sh, scripts/upload-sbom-dependency-track.sh,
     scripts/upload-scan-defectdojo.sh, scripts/sign-image.sh -->

This page sends the released image's software bill of materials (SBOM) to Dependency-Track and
its findings to DefectDojo, optionally blocks a pull request on severe findings, and signs what
you release. Diatreme scans the image you ship (the base image's packages plus whatever your
Dockerfile added), not your source dependencies; Chargate covers those (see
[Integrations: Chargate](../integrations/chargate.md)).

## Before you start

- Images already built and promoted by Diatreme (see [Build images in CI](build-images-in-ci.md)).
- For the sinks: a Dependency-Track server and an API key with `BOM_UPLOAD` (plus
  `PROJECT_CREATION_UPLOAD` while `dependency-track-auto-create` is `true`), and a DefectDojo
  server with an API v2 token.

## Report the released image

Put `image-scan` and the sink inputs on the **release** step:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    environment: prod
    image_name: my-app
    image-scan: 'true'
    dependency-track-url: ${{ vars.DEPENDENCYTRACK_URL }}
    dependency-track-api-key: ${{ secrets.DEPENDENCYTRACK_API_KEY }}
    defectdojo-url: ${{ vars.DEFECTDOJO_URL }}
    defectdojo-api-key: ${{ secrets.DEFECTDOJO_API_KEY }}
    defectdojo-product-name: my-app
```

`image-scan` defaults to `false`, so setting the sink URLs alone does nothing. With it on, the
step **Scan released images and report** runs Trivy against each promoted release tag and:

- uploads the image's CycloneDX SBOM to Dependency-Track as project `<owner>/<image> (image)`,
  version `<release tag>`, tagged `repo:<repository name>` and `sbom:image`;
- reimports the Trivy findings (scan type `Trivy Scan`) into DefectDojo product
  `defectdojo-product-name`, engagement `Diatreme image scan`, or into the engagement id in
  `defectdojo-engagement` if you set one.

The `(image)` suffix keeps this project apart from the source-dependency project Chargate
uploads for the same repository, and the `repo:` tag lets anything downstream group a
repository's projects even when it builds several images.

Only the released scan reports. The sinks describe what's deployed, so they get one project
version per release, not one per pull request. Each sink is failure-isolated: an outage or a
rejection is a warning, unless you set `image-scan-strict: 'true'`. A scanner that can't run is
a build error, never a silent pass.

## Block a pull request on severe findings

In `mode: ci`, `image-scan` scans the `pr-<N>` candidate for the gate and the log, and reports
to no sink. Add `image-scan-gate` to fail the build when findings at or above
`image-scan-severity` (default `CRITICAL,HIGH`) exist:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: ci
    image-scan: 'true'
    image-scan-gate: 'true'
```

The gate applies to `mode: ci` only. By release time the tag is cut and the image is pushed, so
a gate there could only paint a finished release red.

## Sign released images

`image-sign: true` signs each released image with cosign in keyless mode and attaches SLSA build
provenance, by digest, during `mode: release`. It's off by default.

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    image-sign: true
```

The job needs `attestations: write`, `packages: write` and `id-token: write`. Signing goes by
digest rather than by tag, so a later retag can't change what was signed. The number of images
signed comes back in the `image-signed` output.

## Verify

- A `mode: ci` scan shows a **Scan findings (CRITICAL,HIGH)** row in the job summary, and a
  release with signing shows an **Images signed** row. The released scan reports in its step
  log, not the summary.
- The log of **Scan released images and report** names each upload and its HTTP status.
- In Dependency-Track, open the `(image)` project and check its components count, not only the
  vulnerability counts: a project with an ingested BOM and no known CVEs looks the same as one
  that ingested nothing.
- Check a signature:

    ```bash
    cosign verify ghcr.io/<owner>/my-app@sha256:<digest> \
      --certificate-identity-regexp 'https://github.com/<owner>/<repo>/' \
      --certificate-oidc-issuer https://token.actions.githubusercontent.com
    gh attestation verify oci://ghcr.io/<owner>/my-app@sha256:<digest> --owner <owner>
    ```

## Undo

Remove `image-scan` or the sink URLs to stop reporting; projects already in Dependency-Track and
DefectDojo stay until you delete them there. Remove `image-sign` to stop signing.

## Troubleshooting

`HTTP 400 {"detail":"Unrecognized specVersion 1.7"}` from Dependency-Track means the server
doesn't accept the CycloneDX version Trivy wrote. The uploader relabels the SBOM down to
`DT_MAX_CYCLONEDX_SPEC` (default `1.6`) before uploading. Other failures are in
[Errors](../reference/errors.md), and every input is on
[Image scanning and SBOM routing](../reference/inputs/scanning.md).

## Next

- [Integrations: Ponvara](../integrations/ponvara.md) turns those findings into GitHub issues.
- [Resume an interrupted promote](skip-published-images.md).
