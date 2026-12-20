# Ponvara

<!-- sources: scripts/scan-image.sh, scripts/upload-sbom-dependency-track.sh,
     scripts/upload-scan-defectdojo.sh, action.yml -->

[Ponvara](https://docs.magmamoose.com/ponvara/) is the finding bus. It copies findings from
Dependency-Track and GitHub Advanced Security into DefectDojo, then files a GitHub issue for each
new severe finding. Diatreme never calls Ponvara. Its released image's SBOM and scan findings
are inputs to Ponvara, through Dependency-Track and DefectDojo, and Ponvara's issues land in the
repository Diatreme released. The counterpart page is
[Ponvara: Diatreme](https://docs.magmamoose.com/ponvara/integrations/diatreme/).

## The path a finding takes

```mermaid
flowchart LR
    D["Diatreme<br/>mode: release, image-scan"] -->|"SBOM: project 'owner/image (image)'"| DT[("Dependency-Track")]
    D -->|"Trivy Scan reimport:<br/>product from defectdojo-product-name,<br/>engagement 'Diatreme image scan'"| DD[("DefectDojo")]
    DT -->|"ponvara sync: FPF export per project"| P["Ponvara"]
    P -->|"reimport: product = DT project name,<br/>engagement 'Dependency Track'"| DD
    DD -->|"ponvara push-issues:<br/>active findings at High or worse"| P
    P -->|"issue 'fix(security): ...',<br/>label ponvara"| GH["GitHub issue in owner/repo"]
```

## What crosses the boundary

| Hop | Contract |
| --- | --- |
| Diatreme to Dependency-Track | Project `<owner>/<image> (image)`, version = release tag, tags `repo:<name>` and `sbom:image` (plus `dependency-track-project-tags`). |
| Dependency-Track to DefectDojo (`ponvara sync`) | For every active project, Ponvara exports the findings and reimports them into the DefectDojo product named exactly like the project, product type `Dependency-Track`, engagement `Dependency Track` (Ponvara's `DD_PRODUCT_TYPE` and `DD_ENGAGEMENT` defaults). |
| Diatreme to DefectDojo, directly | Diatreme's own Trivy import goes to the product in `defectdojo-product-name` (or the engagement id in `defectdojo-engagement`), engagement `defectdojo-engagement-name`, default `Diatreme image scan`. Ponvara doesn't touch this hop; it reads the result. |
| DefectDojo to GitHub (`ponvara push-issues`) | For each DefectDojo product that maps to a repository, Ponvara files one issue per new finding at `ISSUES_MIN_SEVERITY` (default `High`) or worse, titled `fix(security): <finding title>`, labelled `ponvara` plus `ISSUES_LABELS` (default `security`), with the markers `<!-- ponvara:finding=<key> -->`, `<!-- ponvara:dojo-finding=<id> -->` and, when the finding has one, `<!-- ponvara:sla=YYYY-MM-DD -->`. |

## Map Diatreme's products to a repository

Ponvara files into a repository only when the DefectDojo product name is an `owner/repo`, or
when `ISSUES_PRODUCT_MAP` maps it to one. Neither of Diatreme's product names is an
`owner/repo`:

- The Dependency-Track project `<owner>/<image> (image)` becomes a product with the same name,
  and the `(image)` suffix (with the space before it) stops it matching.
- The direct import uses `defectdojo-product-name`, which in the shared release workflow is the
  bare repository name.

So add both to Ponvara's map, one entry per line or separated by `;`:

```text
ISSUES_PRODUCT_MAP=my-org/my-app (image) = my-org/my-app; my-app = my-org/my-app
```

Ponvara doesn't read the `repo:<name>` tag Diatreme puts on the Dependency-Track project, so
the map is the only join today.

## When one side is missing or fails

- **No Ponvara.** Findings stay in Dependency-Track and DefectDojo, and nobody is told.
- **No map entry.** Ponvara syncs the image findings into DefectDojo and files no issue for
  them.
- **`image-scan` off, or a sink URL empty.** Diatreme sends nothing, so Ponvara has nothing of
  the image's to carry.
- **A Ponvara run fails on one project.** It logs and skips that project; the others still sync.

## Ponvara is released by Diatreme

Ponvara's repository uses the shared release workflow (see
[Integrations](index.md#the-shared-release-workflow)). Diatreme builds its image from its
`docker-bake.hcl` and pushes `ghcr.io/magmamoose/ponvara`.

## Related

- [Scan and sign images](../how-to/scan-and-sign-images.md) for Diatreme's side of the sinks.
- [Integrations: Nievah](nievah.md), which reads the `ponvara` label and SLA marker.
