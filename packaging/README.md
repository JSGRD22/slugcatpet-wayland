# Fedora RPM

The initial target is Fedora 44 x86_64 with system Python 3.14. Build as a
regular user inside a Fedora container. Install the prerequisites there:

```bash
sudo dnf install rpm-build python3-devel pyproject-rpm-macros \
  desktop-file-utils python3-pip python3-setuptools python3-wheel \
  python3-pyside6 python3-numpy python3-pillow python3-gobject \
  python3-cairo gtk-layer-shell gobject-introspection python3-lz4 python3-brotli \
  python3-fsspec python3-attrs python3-archspec
```

From the checkout, run:

```bash
./packaging/build-rpm.sh
```

For the existing Distrobox, use `distrobox enter fedora-toolbox --
./packaging/build-rpm.sh`. Output is under `dist/rpm/RPMS/` and
`dist/rpm/SRPMS/`. The script archives the current working files, including
uncommitted packaging changes. Update the version in both `pyproject.toml`
and the spec when making a release.

Fedora supplies Python, Qt, GTK, Cairo, NumPy, Pillow, and the common UnityPy
helpers. UnityPy and the components listed in `vendor-requirements.txt` are
included privately under `/usr/lib64/slugcatpet-wayland/vendor`. Their
upstream license files are retained. This uses upstream wheels where
available; it is an application RPM, not a Fedora repository submission.

Preparing the private bundle needs network access; `rpmbuild` itself runs
offline. The bundle excludes FMOD, which this app does not use. UnityPy's
audio-helper import is deferred until audio conversion is requested so
sprite extraction works without FMOD. No game assets are packaged. Settings
and extracted sprites remain under `~/.slugcatpet`.
