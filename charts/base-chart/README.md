# base-chart

A Helm chart for basic deployments in Kubernetes, with optional Valkey, RabbitMQ, and Cloud SQL Proxy subcharts.

## Install

```bash
helm install my-release oci://ghcr.io/prefeitura-rio/charts/base-chart
```

See `values.yaml` for configuration options.

## Valkey

The `valkey` subchart is [cloudpirates/valkey](https://github.com/CloudPirates-io/helm-charts/tree/main/charts/valkey) 0.22.1, configured under the `valkey` key.

- With `valkey.architecture: replication` and `valkey.auth.enabled: true`, every pod writes `masterauth` to its config, including the pod that starts as primary. A primary that Sentinel demotes after a failover can authenticate to the new primary and replicate, instead of looping on `NOAUTH Authentication required`.
- `values.yaml` sets the resources defaults that the subchart had in 0.17.0 (`valkey.resources`, `valkey.sentinel.resources`, `valkey.initContainer.resources`), so a release that does not set them keeps the same requests and limits. Values you set are merged over these defaults.
