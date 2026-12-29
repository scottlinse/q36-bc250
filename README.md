# q36-bc250

A Nix flake for running [QuarkStar (q36)](https://github.com/Ninnix/q36) on the AMD BC-250 under NixOS. It builds q36 from upstream and is not part of that project.

## Requirements

- An AMD BC-250 with adequate cooling and power
- NixOS with flakes (tested by evaluation against `nixos-unstable`)
- UMA frame buffer set to 512 MB (see the upstream [BC-250 guide](https://github.com/Ninnix/q36/blob/main/docs/BC250.md))
- About 34 GB of disk for the default model

## Install

```nix
# flake inputs
q36-bc250.url = "github:scottlinse/q36-bc250";
q36-bc250.inputs.nixpkgs.follows = "nixpkgs";
```

```nix
# the BC-250's modules
q36-bc250.nixosModules.default
{
  services.q36.enable = true;
  users.users.YOURUSER.extraGroups = [ "q36" ];
}
```

Rebuild, reboot so the kernel parameters apply, then:

```sh
q36-download-model qwen4-35b
q36 -p "Explain radix trees."
```

## Commands

`q36`, `q36-server`, `q36-agent`, `q36-bench`, `q36-eval` and `q36-download-model`.

The default model is Qwen4-35B-A3B UD-IQ2_XXS. Override it with `-m FILE` or `Q36_MODEL`. Run `q36-download-model --help` for other supported models.

## Server

```nix
services.q36.server = {
  enable = true;
  host = "0.0.0.0";
  openFirewall = true;
  context = 65536;
};
```

The server offers OpenAI-compatible and Anthropic-compatible APIs under `/v1`. It does not check API keys, so keep it on a trusted network. It keeps the model loaded while running.

If the model was downloaded after the rebuild, run `sudo systemctl start q36-server`. Stop it before running `q36` or `q36-agent`.

## Options

All under `services.q36`:

| Option | Default |
| --- | --- |
| `enable` | `false` |
| `governor.enable` | `true` |
| `server.enable` | `false` |
| `server.model` | Qwen4 file in `/var/lib/q36/gguf` |
| `server.host` | `127.0.0.1` |
| `server.port` | `8000` |
| `server.context` | `32768` |
| `server.openFirewall` | `false` |
| `server.extraArgs` | `[ ]` |

## Updating

Versions are pinned by your `flake.lock`.

```sh
nix flake update q36-bc250       # this flake
nix flake update q36-bc250/q36   # upstream q36 only
```

The build patches two upstream lines (shader location and a download symlink). If upstream changes them, the build fails at the patch step and `package.nix` needs updating.

## Notes

- The package builds for Zen 2 and requires a BC-250 at runtime.
- The 40-CU unlock is not included.
