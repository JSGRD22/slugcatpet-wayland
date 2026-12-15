%global debug_package %{nil}
%bcond venv 0
%if %{with venv}
%{!?build_python:%{error:Define build_python with the build virtualenv's Python path}}
%global python3_version %(%{python3} -c 'import sys; print("%s.%s" % sys.version_info[:2])')
%global python3_sitelib %(%{python3} -c 'import sysconfig; print(sysconfig.get_path("purelib", vars={"base": "/usr", "platbase": "/usr"}))')
%endif
%global vendor_dir %{_libdir}/%{name}/vendor
# Private Python distributions must not advertise system-wide providers.
%global __provides_exclude_from ^%{_libdir}/%{name}/.*$
%global __requires_exclude ^python3([.][0-9]+)?dist[(]unitypy[)]

Name:           slugcatpet-wayland
Version:        0.1.2
Release:        2%{?dist}
Summary:        Rain World slugcat desktop pet for Wayland
License:        MIT AND Apache-2.0 AND BSD-3-Clause
URL:            https://github.com/LanRhyme/slugcatpet-wayland
Source0:        %{name}-%{version}.tar.gz
Source1:        %{name}-vendor.tar.gz

%if %{with venv}
BuildRequires:  python3
%else
BuildRequires:  python3-devel
BuildRequires:  pyproject-rpm-macros
%endif
BuildRequires:  desktop-file-utils
BuildRequires:  python3-packaging
# Required for the import checks as well as at runtime.
BuildRequires:  python3-pyside6 >= 6.10
BuildRequires:  python3-numpy >= 2.3
BuildRequires:  python3-pillow >= 12
BuildRequires:  python3-gobject
BuildRequires:  python3-cairo
BuildRequires:  gtk-layer-shell
BuildRequires:  gobject-introspection
BuildRequires:  python3-lz4
BuildRequires:  python3-brotli
BuildRequires:  python3-fsspec
BuildRequires:  python3-attrs
BuildRequires:  python3-archspec >= 0.2

Requires:       python(abi) = %{python3_version}
Requires:       python3-pyside6 >= 6.10
Requires:       qt6-qtwayland
Requires:       python3-numpy >= 2.3
Requires:       python3-pillow >= 12
Requires:       python3-gobject
Requires:       python3-cairo
Requires:       gtk-layer-shell
Requires:       gobject-introspection
Requires:       python3-lz4
Requires:       python3-brotli
Requires:       python3-fsspec
Requires:       python3-attrs
Requires:       python3-archspec >= 0.2

%description
A Wayland desktop pet using Qt and GTK layer-shell. Requires a compositor
supporting layer-shell and a local Rain World installation with Downpour
for first-run sprite extraction. Game assets are not included.

%prep
%autosetup
tar -xzf %{SOURCE1}

%if %{without venv}
%generate_buildrequires
%pyproject_buildrequires -R
%endif

%build
%if %{with venv}
"%{build_python}" -m pip wheel --no-deps --no-build-isolation --no-index --wheel-dir dist .
%else
%pyproject_wheel
%endif

%install
%if %{with venv}
"%{build_python}" -m installer --destdir=%{buildroot} --prefix=%{_prefix} dist/*.whl
%else
%pyproject_install
%pyproject_save_files slugcatpet
%endif
mkdir -p %{buildroot}%{vendor_dir}
cp -a vendor/. %{buildroot}%{vendor_dir}/

# Keep private extraction dependencies out of the system Python namespace.
cat > %{buildroot}%{_bindir}/slugcatpet <<'PY'
#!%{python3} -s
import sys
sys.path.insert(0, "%{vendor_dir}")
from slugcatpet.main import main
main()
PY
chmod 0755 %{buildroot}%{_bindir}/slugcatpet
desktop-file-install --dir=%{buildroot}%{_datadir}/applications slugcatpet-wayland.desktop
install -Dpm0644 packaging/slugcatpet-wayland.svg \
    %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/slugcatpet-wayland.svg
install -Dpm0644 packaging/README.md %{buildroot}%{_docdir}/%{name}/PACKAGING.md

%check
desktop-file-validate %{buildroot}%{_datadir}/applications/slugcatpet-wayland.desktop
cd %{buildroot}
PYTHONPATH=%{buildroot}%{vendor_dir}:%{buildroot}%{python3_sitelib} %{python3} -s -B - <<'PY'
import gi
gi.require_foreign("cairo")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gtk, GtkLayerShell
import cairo
from PySide6 import QtCore, QtGui, QtWidgets, QtNetwork
import UnityPy
from UnityPy import UnityPyBoost
from UnityPy.export import Texture2DConverter
import texture2ddecoder
import etcpak
import astc_encoder
from importlib.metadata import distribution
from pathlib import Path
from packaging.requirements import Requirement
from slugcatpet._paths import resource_dir
assert (resource_dir() / "layouts/saint.json").is_file()
assert (resource_dir() / "icons/check.svg").is_file()
assert not (resource_dir() / "assets").exists()
assert not (Path(UnityPy.__file__).parent.parent / "fmod_toolkit/libfmod").exists()
assert UnityPy.__version__ == "1.25.3"
assert len(texture2ddecoder.decode_bc1(bytes(8), 4, 4)) == 64
for name in ("slugcatpet", "UnityPy", "texture2ddecoder", "etcpak",
             "astc-encoder-py", "fmod_toolkit", "pyfmodex", "tpk_ar"):
    for value in distribution(name).requires or ():
        requirement = Requirement(value)
        if requirement.marker is None or requirement.marker.evaluate():
            assert distribution(requirement.name).version in requirement.specifier, value
PY

%if %{with venv}
%files
%{python3_sitelib}/slugcatpet/
%{python3_sitelib}/slugcatpet-*.dist-info/
%else
%files -f %{pyproject_files}
%endif
%license LICENSE
%doc README.md
%doc %{_docdir}/%{name}/PACKAGING.md
%{_bindir}/slugcatpet
%{_libdir}/%{name}/
%{_datadir}/applications/slugcatpet-wayland.desktop
%{_datadir}/icons/hicolor/scalable/apps/slugcatpet-wayland.svg

%changelog
* Sat Dec 12 2026 Slugcat Pet contributors - 0.1.2-2
- Support Fedora 45 builds using the checkout's virtualenv.

* Mon Nov 09 2026 Slugcat Pet contributors - 0.1.2-1
- Initial Fedora RPM packaging.
