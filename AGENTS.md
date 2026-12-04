# AGENTS.md

Helm charts of Prefeitura do Rio, published as OCI artifacts to
`oci://ghcr.io/prefeitura-rio/charts/<chart>`. Other repositories (Flux
HelmReleases, Kustomize `helmCharts`, Terraform in `prefeitura-rio/infra`)
consume them with a pinned version.

## Layout

- `charts/<chart>/`: one application chart per directory (`Chart.yaml`,
  `values.yaml`, `templates/`, `README.md`). A chart may keep its application
  chart nested as `charts/<chart>/<chart>/`.
- `charts/<chart>/tests/`: helm-unittest suites (`*_test.yaml`) and the values
  files they use.
- `scripts/ci.nu`: the nushell code of the release (`release`, and `prepare`,
  which the pre-bump hooks of `cog.toml` call). Only `release.yaml` and cog run it.
- `.github/workflows/pr.yaml`: runs on every pull request to `main`; checks the
  PR title as a Conventional Commit, then runs `devenv test`.
- `.github/workflows/release.yaml`: runs on push to `main`; runs `devenv test`,
  then releases every chart that the commits release (see Rules).
- `cog.toml`: cocogitto in monorepo mode. Each chart is a package with its own
  path, tag (`<chart>-v<version>`) and `CHANGELOG.md`.
- `devenv.nix`: the tools (helm with helm-unittest, cog, nushell), the
  `nu-lint` and `cog verify` hooks, the `enterTest` block that lints and
  unit-tests every chart, and the tasks `ci:title` and `ci:release`.

## Checks

Run the same check as CI:

```bash
devenv test
```

It builds the dependencies, lints and unit-tests every chart. It must pass
before you open a PR, and the `helm lint and unittest` check of the PR must be
green. `sequin` pulls `valkey` and `base-chart` pulls `rabbitmq` from
`oci://registry-1.docker.io/cloudpirates`; `base-chart` packages its `valkey`
from `charts/base-chart/vendor/valkey`, a patched copy of the upstream package
(see its `README.md`). The built `charts/<chart>/charts/*.tgz` are ignored by
git.

## Rules

- Never edit `version` in `Chart.yaml` by hand: cog writes it. The release
  workflow commits `chore(version): <chart>-v<version> [skip ci]` to `main`,
  writes `charts/<chart>/CHANGELOG.md` and tags `<chart>-v<version>`.
- Every commit and every PR title is a Conventional Commit: `<type>(<scope>): ...`
  with a type from `cog.toml` (`feat`, `fix`, `chore`, `docs`, `refactor`,
  `test`, `revert`). The old `<chart>: ...` subject is rejected.
- The changed files decide which chart is released, not the subject. A `feat`
  or `fix` commit that touches `charts/<chart>/` releases that chart: `feat`
  raises the minor version, `fix` the patch, and `!` or `BREAKING CHANGE` the
  major. A `chore`, `docs`, `refactor` or `test` commit releases nothing. A
  PR that touches two charts releases both.
- Preview a release with `cog bump --package <chart> --auto --dry-run`, or list
  each chart. `cog` needs a clean working tree.
- A new chart needs an entry in `cog.toml` and a first tag
  `<chart>-v<version>` that matches its `Chart.yaml`, because cog finds no
  commits to bump without a tag.
- A chart is a contract with every repository that uses it: keep changes
  backward compatible with the values they already set (new keys default to the
  current behavior), update the chart `README.md` and add helm-unittest cases in
  `charts/<chart>/tests/` for new behavior.
- Adopting a new chart version is a change in the consuming repository, not
  here.
- Never commit secrets, real credentials or personal data in values, tests or
  examples.
