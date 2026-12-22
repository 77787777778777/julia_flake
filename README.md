# julia_flake

Julia with CUDA and Pluto, as a goonix flake (`flake.scm`). The older Nix
flake (`flake.nix`) is still here.

## Pluto

```sh
guix run .#pluto                    # opens in the browser
guix run .#pluto -- notebook.jl     # with a notebook
guix run .#pluto -- --help          # --port, --host, --no-browser
```

The first start installs and compiles the Pluto that `pluto/Manifest.toml`
pins, which takes a few minutes; later ones take seconds. Ctrl-C stops it. If
it does not right after the start, press it again.

Notebooks manage their own packages: write `using CUDA, Plots` in a cell. The
first `using CUDA` downloads CUDA's toolkit.

## Julia

```sh
guix shell .#default                # julia, pluto, julia-fhs, cmake, ninja
guix run .#julia -- script.jl
```

For plain `guix shell` to load the flake, allow it once:

```sh
echo "$PWD" >> ~/.config/guix/shell-authorized-directories
```

In this checkout Julia keeps its packages in `.julia`. Elsewhere it uses the
nearest `.julia` above the current directory, or else `~/.julia`;
`JULIA_DEPOT_PATH` overrides that.

## How it works

`julia` is upstream's binary, run by `julia-fhs` in a bubblewrap namespace
that has the file system layout generic Linux binaries expect. Everything else
(home, devices, network) is the host's. `julia-fhs PROGRAM` runs anything else
that way, for instance a tool from a Julia artifact. `sudo` does not work
inside.

The NVIDIA driver is the host's, found when Julia starts, so nothing here
needs changing when the driver is updated. If it is in an unusual place, set
`JULIA_FHS_DRIVER_PATH` to its directory.

Only x86_64-linux is supported.

## Updating

- Pluto: `guix shell .#default -- julia --project=pluto -e 'using Pkg; Pkg.update()'`
- Julia: `version` and `sha256` of `julia-bin` in
  `guix/julia-flake/packages.scm`, then update Pluto as above.

## Tests

They need the network the first time, and an NVIDIA GPU.

```sh
guix shell .#default -- python3 tests/launcher.py
guix shell .#default -- julia --project=pluto tests/pluto.jl
```
