# Draventis

<!-- sources: scripts/upload-scan-defectdojo.sh, action.yml -->

[Draventis](https://docs.magmamoose.com/draventis/) runs scheduled dynamic application security
tests (DAST) with ZAP and Nuclei against running sites and imports the results into DefectDojo.
Diatreme scans the image before it ships; Draventis probes the service once it's running.
Neither calls the other. They meet in DefectDojo, where one product can hold both sets of
findings, and in Draventis's own releases. The counterpart page is
[Draventis: Diatreme](https://docs.magmamoose.com/draventis/integrations/diatreme/).

## What crosses the boundary

| What | Diatreme | Draventis |
| --- | --- | --- |
| Findings | Trivy image scan of the released image | ZAP and Nuclei findings from a scheduled scan of a URL |
| DefectDojo product | `defectdojo-product-name` | the target's `product`, defaulting to the target's `name` |
| DefectDojo engagement | `defectdojo-engagement-name`, default `Diatreme image scan` | `engagement_prefix` plus the target name, default `DAST - <name>` |
| DefectDojo product type | `defectdojo-product-type` | `product_type` |
| Closing fixed findings | `defectdojo-close-old`, default `true` | `close_old_findings`, default `true` |

When the product names match, one DefectDojo product holds the image findings and the DAST
findings for the same application, in separate engagements, and
[Ponvara](ponvara.md) files issues from both through the same product mapping.

Draventis is also released by Diatreme: its repository uses the shared release workflow, and
Diatreme builds its scanner image from `docker-bake.hcl`, passing `REGISTRY`, `IMAGE_NAME` and
`VERSION` to the bake file and pushing the result.

## Wire them together

Use one product name on both sides. In the release workflow:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    environment: prod
    image-scan: 'true'
    defectdojo-url: ${{ vars.DEFECTDOJO_URL }}
    defectdojo-api-key: ${{ secrets.DEFECTDOJO_API_KEY }}
    defectdojo-product-name: my-app
```

In Draventis's targets file:

```yaml
targets:
  - name: my-app-staging
    url: https://my-app.staging.example.com
    product: my-app
    policy: baseline
    schedule: nightly
```

## When one side is missing or fails

- **Different product names.** Both still import, into two products, and DefectDojo shows the
  application twice.
- **No Draventis.** Nothing tests the running service; the image findings stand alone.
- **A DefectDojo outage.** Diatreme's import is failure-isolated and only warns unless
  `image-scan-strict` is on.

## Related

- [Scan and sign images](../how-to/scan-and-sign-images.md)
- [Integrations: Ponvara](ponvara.md)
