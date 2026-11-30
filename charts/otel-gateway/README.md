# otel-gateway

An OpenTelemetry collector with a Tailscale sidecar in userspace mode. The collector receives OTLP in the cluster and exports it to a collector on the tailnet through the HTTP proxy of the sidecar.

It works on GKE Autopilot, because userspace mode needs no `NET_ADMIN` and no `/dev/net/tun`.

## Install

```bash
helm install otel oci://ghcr.io/prefeitura-rio/charts/otel-gateway --version 1.0.0 \
  --set tailscale.hostname=otel-collector-my-cluster \
  --set tailscale.authKey.existingSecret=otel-collector-tailscale \
  --set export.endpoint=signoz-otlp.<tailnet>.ts.net:4317
```

The Secret holds one key, `TS_AUTHKEY`. Use an OAuth client secret with `?ephemeral=true&preauthorized=true`, so a stopped pod leaves the tailnet.

## Tailscale ACL

The tags of the node need a grant to the receiving collector on the export port. The OAuth client that mints the auth key must be allowed to use the tags.

See `values.yaml` for all values.
