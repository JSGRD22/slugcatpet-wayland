# Fedora RPM

Build as a regular user on the target Fedora release, either on the host or
inside a Fedora container. Fedora 45 with system Python 3.15 has been tested.
The release tag, architecture, Python ABI, and installation paths come from
the build host; rebuild the RPM on each target Fedora release.

Install the system runtime dependencies and RPM tools:

```bash
sudo dnf install rpm-build gcc-c++ desktop-file-utils python3-packaging \
  python3-pyside6 python3-numpy python3-pillow python3-gobject \
  python3-cairo gtk-layer-shell gobject-introspection python3-lz4 python3-brotli \
  python3-fsspec python3-attrs python3-archspec qt6-qtwayland
```

The build script uses the checkout's `.venv` when present. Prepare its build
tools, then build:

```bash
# For a new checkout, create .venv first: /usr/bin/python3 -m venv .venv
.venv/bin/python -m pip install 'setuptools>=77' wheel installer
./packaging/build-rpm.sh
```

Set `BUILD_PYTHON=/absolute/path/to/venv/bin/python` to select another build
environment. An invalid override stops the build. The selected interpreter
must match `/usr/bin/python3`, including its ABI and base installation.
Build tools stay in the virtualenv; the installed application uses system
Python and Fedora's runtime dependencies.

Without `.venv`, the script uses `python3` from `PATH` and the Fedora
pyproject RPM macros. This mode also needs `python3-devel`,
`pyproject-rpm-macros`, `python3-pip`, `python3-setuptools`, and `python3-wheel`.

Output is under `dist/rpm/RPMS/` and `dist/rpm/SRPMS/`; temporary files and
the default pip cache also stay under `dist/`. The script archives the
current working files, including
uncommitted packaging changes. Update the version in both `pyproject.toml`
and the spec when making a release.

Fedora supplies Python, Qt, GTK, Cairo, NumPy, Pillow, and the common UnityPy
helpers. UnityPy and the components listed in `vendor-requirements.txt` are
included privately under the target's RPM library directory, for example
`/usr/lib64/slugcatpet-wayland/vendor` on x86_64. Their
upstream license files are retained. This uses upstream wheels where
available; it is an application RPM, not a Fedora repository submission.

Preparing the private bundle needs network access; `rpmbuild` itself runs
offline. The bundle excludes FMOD, which this app does not use. UnityPy's
audio-helper import is deferred until audio conversion is requested so
sprite extraction works without FMOD. No game assets are packaged. Settings
and extracted sprites remain under `~/.slugcatpet`.

## Fedora and Python upgrades

After a Fedora upgrade, recreate `.venv` with `/usr/bin/python3` and install
its build tools again. A virtualenv can still point to `python3` after an
upgrade while its pip and extensions remain under the old Python version.
The script checks pip and the interpreter ABI before preparing the bundle.
Do not reuse headers copied into an old virtualenv.

pip selects cached or upstream wheels compatible with the current Python
and architecture. When a pinned dependency has no compatible wheel, it
builds from source using `gcc-c++` and matching Python development headers.
Install `python3-devel`, or download and extract its headers locally without
installing it (run from the checkout):

```bash
headers_dir=$(mktemp -d "$PWD/dist/python-headers.XXXXXX")
python_devel=$(rpm -q --qf 'python3-devel-%{EVR}.%{ARCH}' python3-libs)
python_include=$(/usr/bin/python3 -c 'import sysconfig; print(sysconfig.get_path("include"))')
dnf download --destdir="$headers_dir" "$python_devel"
rpm2cpio "$headers_dir"/*.rpm | cpio -idm --quiet -D "$headers_dir"
mkdir -p .venv/include
cp -a "$headers_dir$python_include/." .venv/include/
```

This requires `dnf download` and `cpio`. Matching the installed
`python3-libs` version avoids building against headers from a pending Python
update. If that exact development RPM is no longer available, update the
system Python packages together before retrying.

Pinned versions in `vendor-requirements.txt` keep the private bundle
consistent. New Python releases can require upstream dependency updates;
the build stops on compilation, import, or dependency failures. When
changing UnityPy, also update its version check and review the FMOD import
patch. The RPM checks import native decoders, validate dependency versions,
and check packaged resources and the desktop entry before producing output.

An SRPM built using `.venv` can be rebuilt with the same interpreter option:

```bash
rpmbuild --rebuild --with venv \
  --define "build_python $PWD/.venv/bin/python" dist/rpm/SRPMS/*.src.rpm
```

Alternatively, rebuild the SRPM with Fedora's pyproject RPM build dependencies
installed and omit the virtualenv options.
