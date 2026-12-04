# base-chart

A Helm chart for basic deployments in Kubernetes, with optional Valkey, RabbitMQ, and Cloud SQL Proxy subcharts.

## Install

```bash
helm install my-release oci://ghcr.io/prefeitura-rio/charts/base-chart
```

See `values.yaml` for configuration options.

## Valkey

The `valkey` subchart is [cloudpirates/valkey](https://github.com/CloudPirates-io/helm-charts/tree/main/charts/valkey) 0.22.1, configured under the `valkey` key.

- The subchart comes from `vendor/valkey` (`repository: file://vendor/valkey`), a copy of the `oci://registry-1.docker.io/cloudpirates/valkey` 0.22.1 package with one change: the `sentinel` container prints `sentinel.conf` with the values of `sentinel auth-pass` and `requirepass` replaced by `****`, instead of `cat /tmp/sentinel.conf`, which wrote the Valkey password to the pod log. Upstream still runs the `cat` (0.26.2). To move to another version, replace `vendor/valkey` with the new package (`helm pull oci://registry-1.docker.io/cloudpirates/valkey --version <v> --untar`), apply the same change to `templates/statefulset.yaml` and run the tests: `tests/valkey_test.yaml` fails while the script prints `sentinel.conf` as it is.
- With `valkey.architecture: replication` and `valkey.auth.enabled: true`, every pod writes `masterauth` to its config, including the pod that starts as primary. A primary that Sentinel demotes after a failover can authenticate to the new primary and replicate, instead of looping on `NOAUTH Authentication required`.
- `values.yaml` sets the resources defaults that the subchart had in 0.17.0 (`valkey.resources`, `valkey.sentinel.resources`, `valkey.initContainer.resources`), so a release that does not set them keeps the same requests and limits. Values you set are merged over these defaults.
