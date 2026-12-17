# ARM64 Home Assistant Debian bundle builder

This directory is a self-contained source tree for a public GitHub repository. It builds a Debian Bookworm ARM64 package containing a uv-managed Python runtime and Home Assistant Core. It does not include or need the HTC Hub firmware tree.

## Create the hosting repository

Create an empty public GitHub repository, then copy the contents of this directory into its root, preserving `.github/workflows/build-arm64-deb.yml`. Commit and push to `main`. The workflow also supports manual runs from **Actions → Build ARM64 Home Assistant bundle → Run workflow**.

The workflow runs on GitHub's standard Ubuntu ARM64 runner and uploads the `.deb` as a 30-day workflow artifact. Download it from the completed workflow run's **Artifacts** section. No secrets are needed.

## Build locally

Requirements: Docker with Buildx, `dpkg-deb`, and an ARM64-capable build host or configured Buildx emulation.

```sh
./build-bundle.sh
```

The package appears under `out/debs/`. Override build inputs with `HA_VERSION`, `HA_ARCH`, `HA_SUITE`, and `HA_LANGUAGES` environment variables. `HA_LANGUAGES` defaults to `all`; for example, `HA_LANGUAGES=en,zh_CN ./build-bundle.sh` retains English and Simplified Chinese integration translations (`zh_CN` maps to Home Assistant's `zh-Hans` files).

## Package behavior

- Owns `/opt/ha/python`, `/opt/ha/venv`, and its systemd service.
- Keeps `/var/lib/homeassistant` out of the package file list so config and `.storage` survive package upgrades and removal.
- Builds wheels where available and builds `pyric` from source because it has no usable ARM64 wheel.
- Supports build-time locale selection; missing integration strings fall back to English in Home Assistant.
- Does not run `dh_python3`, `dh_shlibdeps`, or mutate the host system.

The version, Python version, uv version, runtime library dependencies, and service policy are declared in `Dockerfile`. Review dependency SONAMEs when changing `HA_SUITE`.

## Current limitations

This is a first packaging baseline. The Python environment is not yet locked with a committed uv lockfile, and the package has not yet been installed or run on the Hub. Treat the first artifact as a build candidate until runtime and upgrade behavior are checked on a disposable image or test device.
