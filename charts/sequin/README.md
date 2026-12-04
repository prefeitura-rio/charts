# sequin

Helm chart for [Sequin](https://github.com/sequinstream/sequin), with external PostgreSQL (Cloud SQL) and Valkey cache.

> Forked from https://github.com/sequinstream/helm-chart-sequin, adapted for our purposes.

## Install

```bash
helm install my-release oci://ghcr.io/prefeitura-rio/charts/sequin
```

See `values.yaml` for configuration options.

## Valkey

The `valkey` subchart (`condition: valkey.enabled`; `values.yaml` does not set the key, so it is rendered unless you set `valkey.enabled: false`) is [cloudpirates/valkey](https://github.com/CloudPirates-io/helm-charts/tree/main/charts/valkey) 0.17.0, configured under the `valkey` key.

- The subchart comes from `vendor/valkey` (`repository: file://vendor/valkey`), a copy of the `oci://registry-1.docker.io/cloudpirates/valkey` 0.17.0 package with one change: the `sentinel` container prints `sentinel.conf` with the values of `sentinel auth-pass` and `requirepass` replaced by `****`, instead of `cat /tmp/sentinel.conf`, which wrote the Valkey password to the pod log when `valkey.architecture: replication`, `valkey.sentinel.enabled` and `valkey.auth.enabled` are set. To move to another version, replace `vendor/valkey` with the new package (`helm pull oci://registry-1.docker.io/cloudpirates/valkey --version <v> --untar`), apply the same change to `templates/statefulset.yaml` and run the tests: `tests/valkey_test.yaml` fails while the script prints `sentinel.conf` as it is.
