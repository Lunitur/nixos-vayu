# Kernel development

Edit the kernel in `linux-vayu` and build it from this repository. Keep the
phone's system configuration in your own flake. The development build caches
target and host compiler output between kernel changes. System builds reuse the
same kernel derivation.

Nixpkgs' `linuxManualConfig` puts `Image`, `dtbs/`, and `build.config` in the
main output. Modules are in the separate `modules` output, which NixOS picks
up automatically. Use `nix build '.#kernel^out,modules'` to inspect both.
To preview the merged configuration without compiling the kernel, run
`nix build .#kernel.configfile --out-link result-config`. Check `build.config`
for the final settings after the kernel probes the build tools.

## One-time cache setup

On the build host, create a cache writable by Nix build users and expose it to
the sandbox:

```sh
sudo install -d -o root -g nixbld -m 2770 /var/cache/ccache
```

The host's Nix settings must include:

```nix
nix.settings.extra-sandbox-paths = [ "/var/cache/ccache" ];
```

This host already has that sandbox setting. Cache compression is enabled and
the cache size limit is 20 GiB. The first build populates the cache. Subsequent
builds reuse unchanged compilations; linking and installation still run.
Development builds use a stable GCC random seed so changing the derivation's
output path does not invalidate every cached compilation.

Set `hardware.vayu.kernel.ccache.enable = true;` to use ccache for normal NixOS
builds of the Vayu kernel. The option uses `/var/cache/ccache` on the build host.
To share the standalone `kernel-dev` output, select the kernel package from the
same Vayu flake and match its Nixpkgs pin.

## Build and deploy

Build the development kernel from this repository:

```sh
nix build .#kernel-dev -L --out-link result-kernel-dev
```

Select it in your own configuration flake by passing the Vayu input package as
the kernel:

```nix
{
  # ...
  hardware.vayu.kernel.package = vayu.packages.x86_64-linux.kernel-dev;
}
```

Then build and deploy your system as usual:

```sh
nix build /path/to/your/config#nixosConfigurations.phone.config.system.build.toplevel \
  -L --out-link result-system
```

The kernel package uses `kernel-dev` regardless of the Nixpkgs revision your
configuration follows. The image, modules, and DTBs all come from that kernel
build; the initrd and system generation are rebuilt as needed.

Make kernel changes in [Lunitur/linux-vayu](https://gitlab.nura.eco/Lunitur/linux-vayu)
on the `vayu` branch. Set NixOS kernel configuration options in
`kernel/vayu-config.nix`. To test a local kernel checkout at
`../linux-vayu`, stage new source files and build it with the same compiler
cache as the pinned kernel.

```sh
nix build --impure --out-link result-kernel-dev --expr '
  let vayu = builtins.getFlake (toString ./.);
  in vayu.packages.${builtins.currentSystem}.kernel-dev.override {
    src = (builtins.fetchGit { url = toString ../linux-vayu; }).outPath;
  }
'
```

After committing and publishing kernel changes, update the archive revision
and unpacked hash in `kernel/source.nix`. Use the updated pin for the
system build.

Keep the result symlinks to retain the built closures across garbage
collection.

## Overrides and verification

`VAYU_CCACHE_DIR` selects another absolute cache path. It must be writable by
Nix build users and exposed through `extra-sandbox-paths`. Use the same value
for both the standalone kernel and system builds; changing it changes the
compiler wrappers and kernel derivation.

When your system selects the same `kernel-dev` package, these commands return
the same derivation path:

```sh
nix eval --impure --raw .#kernel-dev.drvPath
nix eval --impure --raw \
  /path/to/your/config#nixosConfigurations.phone.config.boot.kernelPackages.kernel.drvPath
```

Check cache statistics with the pinned ccache:

```sh
sudo env CCACHE_DIR=/var/cache/ccache CCACHE_MAXSIZE=20G \
  "$(nix build --no-link --print-out-paths .#ccache.out)/bin/ccache" --show-stats
```
