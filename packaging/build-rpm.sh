#!/usr/bin/bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_dir"
version=$(python3 -c 'import tomllib; print(tomllib.load(open("pyproject.toml", "rb"))["project"]["version"])')
if [[ "$version" != "$(rpmspec -q --srpm --qf '%{VERSION}' packaging/slugcatpet.spec)" ]]; then
    echo 'The versions in pyproject.toml and packaging/slugcatpet.spec must match.' >&2
    exit 1
fi
topdir="$repo_dir/dist/rpm"
mkdir -p "$topdir"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
workdir=$(mktemp -d "$topdir/prepare.XXXXXX")
trap 'rm -rf -- "$workdir"' EXIT

# Resolve only the missing components; Fedora supplies the other dependencies.
python3 -m pip wheel --no-deps --no-build-isolation \
    --wheel-dir "$workdir/wheels" -r packaging/vendor-requirements.txt
python3 -m pip install --no-deps --no-index --no-compile \
    --target "$workdir/vendor" "$workdir"/wheels/*.whl

python3 - "$workdir/vendor" <<'PY'
from pathlib import Path
import shutil
import sys

vendor = Path(sys.argv[1])
# Only image extraction is used. Do not distribute the proprietary FMOD runtime.
shutil.rmtree(vendor / "fmod_toolkit/libfmod")
converter = vendor / "UnityPy/export/AudioClipConverter.py"
source = converter.read_text()
assert source.count("\nimport fmod_toolkit\n") == 1
assert source.count("    return fmod_toolkit.raw_to_wav(") == 1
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
rpmbuild -ba --define "_topdir $topdir" \
    "$topdir/SPECS/slugcatpet.spec"
