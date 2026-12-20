# Image scanning and SBOM routing

<!-- sources: action.yml -->

The Trivy scan and the Dependency-Track and DefectDojo sinks.

Generated from `action.yml` by `scripts/gen_action_reference.py`. The other input
groups and every output are on the [Action reference](../action.md) page.

| Input | Default | Description |
| --- | --- | --- |
| `image-scan` | `false` | Scan the built image and emit its SBOM + findings. In `mode: ci` this scans the pr-&lt;N&gt; candidate for the gate; in `mode: release` it scans the promoted release tag and ships the results to the configured sinks. Off by default. Requires `image_name`. |
| `image-scan-severity` | `CRITICAL,HIGH` | Trivy `--severity` filter for findings and the optional gate (comma-separated). The CycloneDX SBOM still inventories all components. |
| `image-scan-scanners` | `vuln,secret,misconfig` | Trivy `--scanners` to run for the findings report. Default covers OS/lib CVEs, secrets baked into layers, and image misconfigurations. |
| `image-scan-gate` | `false` | Block the build when findings at/above `image-scan-severity` exist. Default false (non-blocking, visibility only); start here and tighten later. This is a blunt severity threshold; net-new diffing against the base image is the intended direction. `mode: ci` only: by release time the tag is cut and the image pushed, so a gate there could only paint a finished release red, never un-ship it. |
| `image-scan-strict` | `false` | Treat a \*sink\* failure (Dependency-Track / DefectDojo unreachable or rejecting) as fatal instead of a non-blocking warning. Default false; reporting backends stay failure-isolated, so an outage never fails the PR. |
| `dependency-track-url` | not set | Dependency-Track base URL (e.g. `https://dtrack.example.com`). When set, the RELEASED image's CycloneDX SBOM is uploaded as the assembled-image project; distinct from any source-dependency SBOM project for the same repo. Uploads happen in `mode: release` only; the pr-&lt;N&gt; scan reports nowhere. Empty disables the sink. Outages are non-blocking. |
| `dependency-track-api-key` | not set | Dependency-Track API key with BOM upload permission. Pass a workflow secret. |
| `dependency-track-project-name` | not set | Dependency-Track project name. Defaults to the image repository path (e.g. owner/app). With multiple bake targets, the image leaf name is appended to keep the projects distinct. |
| `dependency-track-project-version` | not set | Dependency-Track project version. Defaults to the released image tag (e.g. v1.2.3). |
| `dependency-track-project-tags` | not set | Extra Dependency-Track project tags, comma-separated (e.g. "team:platform"). `repo:<name>` and `sbom:image` are always added: an image project is named after the IMAGE, and a repo may build several (dunmir -&gt; dunmir-agent, -backend, -frontend), so the project name alone cannot say which repo produced it. Only this workflow knows both, and a consumer grouping a repo's projects needs that join key. |
| `dependency-track-auto-create` | `true` | Create the Dependency-Track project/version on first upload. Default true (the API key then needs PROJECT\_CREATION\_UPLOAD in addition to BOM\_UPLOAD). |
| `defectdojo-url` | not set | DefectDojo base URL (e.g. `https://dd.example.com`). When set, the RELEASED image's Trivy findings report is imported (`mode: release` only, like the Dependency-Track sink). Empty disables the sink. Outages are non-blocking. Optional; the SBOM → Dependency-Track feed already yields component CVEs; this adds OS CVEs / misconfigs / secrets. |
| `defectdojo-api-key` | not set | DefectDojo API v2 token. Pass a workflow secret. |
| `defectdojo-engagement` | not set | DefectDojo engagement id to import into. If empty, set `defectdojo-product-name` to import via auto-created context instead. If both are empty while `defectdojo-url` is set, the import is skipped with a warning (non-blocking). |
| `defectdojo-product-name` | not set | DefectDojo product name for the auto-create-context import path (used when `defectdojo-engagement` is empty). |
| `defectdojo-product-type` | not set | DefectDojo product type for the auto-create-context path (optional). |
| `defectdojo-engagement-name` | not set | DefectDojo engagement name for the auto-create-context path. Default "Diatreme image scan". |
| `defectdojo-close-old` | `true` | Close findings that are no longer present, on reimport. Default true. Diatreme imports via DefectDojo's reimport-scan so one Test per engagement is updated across PR re-runs (mirrors Chargate). |
