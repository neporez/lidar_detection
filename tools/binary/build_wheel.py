#!/usr/bin/env python3
"""! @file
@brief Build a Cython-compiled wheel of a pure-Python package tree (used for pcdet, the OpenPCDet fork in third_party/).

    python tools/binary/build_wheel.py <package source dir> <top-level package name> <output dir> [--keep REGEX ...]

Every module except __init__.py (and modules whose source matches a --keep regex, default: modules that use numba, which
needs Python bytecode) is compiled to a .so; the .py sources of compiled modules are not included. Package data (yaml,
json, prebuilt CUDA extension .so files, ...) is copied as is, so run this where the CUDA ops are already built (an
installed / editable checkout). The wheel is tagged for the running interpreter and platform.
"""
import argparse, os, re, shutil, subprocess, sys, tempfile

ap = argparse.ArgumentParser()
ap.add_argument('src_dir'); ap.add_argument('package'); ap.add_argument('out_dir')
ap.add_argument('--version', default=None, help='wheel version (default: from the package or 0.0.0)')
ap.add_argument('--keep', action='append', default=[r'\bnumba\b'], help='regex; modules whose source matches stay as .py')
ap.add_argument('--keep-path', action='append', default=[r'hungarian_assigner\.py$'], help='regex on the module path; matching modules stay as .py (e.g. upstream code Cython rejects)')
ap.add_argument('--data', action='append', default=['*.yaml', '*.yml', '*.json', '*.so', '*.txt', '*.cu', '*.h'], help='package data glob (relative to each package dir)')
a = ap.parse_args()
src = os.path.abspath(a.src_dir); pkg = a.package; out = os.path.abspath(a.out_dir); os.makedirs(out, exist_ok=True)
keep = [re.compile(k) for k in a.keep]; keep_path = [re.compile(k) for k in a.keep_path]

tmp = tempfile.mkdtemp(prefix='wheel_'); dst = os.path.join(tmp, pkg)
shutil.copytree(os.path.join(src, pkg), dst, symlinks=False, ignore=shutil.ignore_patterns('__pycache__', '*.pyc', 'cython_build', 'build'))
version = a.version
if version is None:
    try:
        version = subprocess.check_output([sys.executable, '-c', 'import %s, sys; print(getattr(%s, "__version__", "0.0.0"))' % (pkg, pkg)], cwd=src, text=True).strip()
    except Exception:
        version = '0.0.0'
m = re.match(r'(\d+(?:\.\d+)*)(.*)', version)   # PEP 440: public part + local label
local = re.sub(r'[^0-9A-Za-z.]+', '.', m.group(2)).strip('.') if m and m.group(2) else ''
version = (m.group(1) if m else '0.0.0') + ('+' + local if local else '')

compiled, kept = [], []
for root, dirs, files in os.walk(dst):
    dirs[:] = [d for d in dirs if d != '__pycache__']
    for f in files:
        if not f.endswith('.py') or f == '__init__.py': continue
        p = os.path.join(root, f); text = open(p, encoding='utf-8', errors='replace').read()
        rel = os.path.relpath(p, tmp)
        if any(k.search(text) for k in keep) or any(k.search(rel) for k in keep_path): kept.append(rel); continue
        compiled.append(rel)
# every directory becomes a package (namespace dirs such as cfgs/ get an empty __init__ only if they hold .py files -> leave data dirs alone)
setup_py = f'''
import os, glob
from setuptools import setup, Extension, find_packages
from setuptools.command.build_py import build_py as _build_py
from Cython.Build import cythonize
COMPILED = {compiled!r}
exts = [Extension(m[:-3].replace(os.sep, '.'), [m]) for m in COMPILED]
class build_py(_build_py):
    def find_package_modules(self, package, package_dir):
        mods = super().find_package_modules(package, package_dir)
        return [m for m in mods if os.path.relpath(m[2]) not in COMPILED]
def data_files():
    out = {{}}
    for root, dirs, files in os.walk({pkg!r}):
        pk = root.replace(os.sep, '.')
        for f in files:
            if any(__import__('fnmatch').fnmatch(f, g) for g in {a.data!r}):
                out.setdefault(pk, []).append(f)
    return out
setup(name={pkg!r}, version={version!r}, packages=find_packages(include=[{pkg!r}, {pkg!r} + '.*']), package_data=data_files(), include_package_data=False,
      ext_modules=cythonize(exts, compiler_directives={{'language_level': '3', 'embedsignature': True}}, build_dir='cython_build', quiet=True, nthreads=4),
      cmdclass={{'build_py': build_py}}, zip_safe=False)
'''
open(os.path.join(tmp, 'setup.py'), 'w').write(setup_py)
# data directories without __init__.py (e.g. pcdet/datasets/kriso/...) are regular packages in pcdet; directories that only hold data are not importable packages
# -> add an empty __init__.py to every directory that has files to ship so that package_data finds them
for root, dirs, files in os.walk(dst):
    dirs[:] = [d for d in dirs if d != '__pycache__']
    if files and '__init__.py' not in files and any(f.endswith(('.py', '.yaml', '.yml', '.json', '.so', '.txt')) for f in files):
        open(os.path.join(root, '__init__.py'), 'w').close()
print('[build_wheel] %s %s: %d modules compiled, %d kept as .py: %s' % (pkg, version, len(compiled), len(kept), ', '.join(kept)))
r = subprocess.run([sys.executable, '-m', 'pip', 'wheel', '--no-deps', '--no-build-isolation', '-w', out, tmp], capture_output=True, text=True)
if r.returncode != 0:
    sys.stderr.write('\n'.join(r.stdout.splitlines()[-40:] + r.stderr.splitlines()[-40:]) + '\n'); sys.exit('[build_wheel] pip wheel failed (temp dir kept: %s)' % tmp)
whl = sorted(f for f in os.listdir(out) if f.startswith(pkg.replace('-', '_')) and f.endswith('.whl'))[-1]
print('[build_wheel] wrote', os.path.join(out, whl))
shutil.rmtree(tmp, ignore_errors=True)
