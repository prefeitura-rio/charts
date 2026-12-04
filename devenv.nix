{ pkgs, ... }:

let
  helm = pkgs.wrapHelm pkgs.kubernetes-helm {
    plugins = [ pkgs.kubernetes-helmPlugins.helm-unittest ];
  };
in
{
  packages = [
    helm
    pkgs.cocogitto
    pkgs.nushell
  ];

  git-hooks.hooks = {
    prettier = {
      enable = true;
      types = [ "yaml" ];
      # vendor/ holds upstream chart copies, kept byte for byte as published.
      excludes = [
        "templates/"
        "/vendor/"
      ];
    };
    nu-lint = {
      enable = true;
      name = "nu-lint";
      entry = "${pkgs.nu-lint}/bin/nu-lint --config .nu-lint.toml";
      files = "\\.nu$";
      language = "system";
    };
    cog = {
      enable = true;
      name = "cog";
      entry = "${pkgs.cocogitto}/bin/cog verify --file";
      stages = [ "commit-msg" ];
      language = "system";
    };
  };

  enterTest = ''
    set -e
    for chart in charts/*/; do
      if [ -f "$chart/Chart.yaml" ]; then
        helm dependency build "$chart"
        helm lint "$chart"
        helm unittest "$chart"
      fi
    done
  '';

  tasks = {
    "ci:title".exec = "git config user.name ci && git config user.email ci@localhost && cog verify \"$TITLE\"";
    "ci:release".exec = "nu scripts/ci.nu release";
  };
}
