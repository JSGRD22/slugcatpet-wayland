#!/usr/bin/bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_dir"
if [[ -n "${BUILD_PYTHON:-}" ]]; then
    build_python=$BUILD_PYTHON
elif [[ -d "$repo_dir/.venv" ]]; then
    build_python="$repo_dir/.venv/bin/python"
else
    build_python=$(command -v python3)
fi
if ! build_python=$(command -v -- "$build_python"); then
    echo 'Build Python not found. Set BUILD_PYTHON or recreate .venv with /usr/bin/python3.' >&2
    exit 1
fi
# Keep the virtualenv path: resolving its symlink would select system Python.
build_python=$("$build_python" -c 'import sys; print(sys.executable)')
python_abi='import sys, sysconfig; print(sys.version_info[:2], sysconfig.get_config_var("SOABI"), sys.base_prefix)'
if [[ "$("$build_python" -c "$python_abi")" != "$(/usr/bin/python3 -c "$python_abi")" ]]; then
    echo 'Build Python must match /usr/bin/python3. Recreate .venv after a Fedora Python upgrade.' >&2
    exit 1
fi
if ! "$build_python" -m pip --version >/dev/null; then
    echo 'pip is missing from the build Python. Recreate .venv or install pip there.' >&2
    exit 1
fi
rpm_options=()
if "$build_python" -c 'import sys; sys.exit(0 if sys.prefix != sys.base_prefix else 1)'; then
    if ! "$build_python" -c 'import setuptools, installer'; then
        echo 'Install build tools with: .venv/bin/python -m pip install "setuptools>=77" wheel installer' >&2
        exit 1
    fi
    rpm_options+=(--with venv --define "build_python $build_python")
fi
version=$("$build_python" -c 'import tomllib; print(tomllib.load(open("pyproject.toml", "rb"))["project"]["version"])')
if [[ "$version" != "$(rpmspec "${rpm_options[@]}" -q --srpm --qf '%{VERSION}' packaging/slugcatpet.spec)" ]]; then
    echo 'The versions in pyproject.toml and packaging/slugcatpet.spec must match.' >&2
    exit 1
fi
topdir="$repo_dir/dist/rpm"
export PIP_CACHE_DIR=${PIP_CACHE_DIR:-"$repo_dir/dist/pip-cache"}
export PIP_DISABLE_PIP_VERSION_CHECK=1
mkdir -p "$topdir"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS,tmp}
workdir=$(mktemp -d "$topdir/prepare.XXXXXX")
trap 'rm -rf -- "$workdir"' EXIT

# Resolve only the missing components; Fedora supplies the other dependencies.
# pip selects wheels for the current interpreter and compiles missing ones.
"$build_python" -m pip wheel --no-deps --no-build-isolation \
    --wheel-dir "$workdir/wheels" -r packaging/vendor-requirements.txt
"$build_python" -m pip install --no-deps --no-index --no-compile \
    --target "$workdir/vendor" "$workdir"/wheels/*.whl

"$build_python" - "$workdir/vendor" <<'PY'
from pathlib import Path
import shutil
import sys

vendor = Path(sys.argv[1])
# Only image extraction is used. Do not distribute the proprietary FMOD runtime.
shutil.rmtree(vendor / "fmod_toolkit/libfmod")
converter = vendor / "UnityPy/export/AudioClipConverter.py"
source = converter.read_text()
if (source.count("\nimport fmod_toolkit\n") != 1
        or source.count("    return fmod_toolkit.raw_to_wav(") != 1):
    raise SystemExit("UnityPy's audio helper changed; update the FMOD import patch before building.")
source = source.replace("\nimport fmod_toolkit\n", "\n")
source = source.replace("    return fmod_toolkit.raw_to_wav(",
                        "    import fmod_toolkit\n\n    return fmod_toolkit.raw_to_wav(")
converter.write_text(source)
shutil.rmtree(vendor / "bin", ignore_errors=True)
PY

tar -czf "$topdir/SOURCES/slugcatpet-wayland-vendor.tar.gz" -C "$workdir" vendor
tar --exclude='__pycache__' --exclude='*.pyc' --exclude='*.pyo' \
    --exclude='slugcatpet/resources/assets' \
    --transform="s,^,slugcatpet-wayland-$version/," \
    -czf "$topdir/SOURCES/slugcatpet-wayland-$version.tar.gz" \
    LICENSE README.md pyproject.toml slugcatpet slugcatpet-wayland.desktop packaging
cp packaging/slugcatpet.spec "$topdir/SPECS/"
rpmbuild -ba --define "_topdir $topdir" --define "_tmppath $topdir/tmp" "${rpm_options[@]}" \
    "$topdir/SPECS/slugcatpet.spec"
