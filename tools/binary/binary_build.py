"""! @file
@brief Cython build switch shared by the ament_python packages (lidar_perception_detection / _tracking / _viz).

When the environment variable LIDAR_DETECTION_BINARY=1 is set while the package is built (colcon build or pip wheel),
every module of the package except __init__.py is compiled with Cython into a CPython extension module (.so) and the
.py sources are NOT installed. The installed package then contains only __init__.py, the .so modules and the package
data (yaml / json / checkpoint files). Without the variable the packages build exactly as before (pure Python).

Modules that use numba.jit cannot be compiled (numba needs Python bytecode) and are kept as .py: pass their names in
keep_py. Usage in setup.py:

    from binary_build import binary_kwargs
    setup(..., **binary_kwargs(os.path.dirname(os.path.abspath(__file__)), package_name))
"""
import os


def binary_kwargs(pkg_dir, package_name, keep_py=('__init__',)):
    """!
    @brief Extra setup() keyword arguments for a compiled build; {} when LIDAR_DETECTION_BINARY is not set.
    @param pkg_dir      directory that holds setup.py
    @param package_name top-level Python package (directory name)
    @param keep_py      module names (without .py) that stay as source; __init__ must stay
    @return dict with ext_modules and cmdclass, or an empty dict
    """
    if os.environ.get('LIDAR_DETECTION_BINARY') != '1':
        return {}
    from Cython.Build import cythonize
    from setuptools import Extension
    from setuptools.command.build_py import build_py as _build_py

    exts = []
    for root, dirs, files in os.walk(os.path.join(pkg_dir, package_name), followlinks=True):
        dirs[:] = [d for d in dirs if d not in ('__pycache__', 'cython_build')]
        for f in sorted(files):
            if not f.endswith('.py') or f[:-3] in keep_py:
                continue
            rel = os.path.relpath(os.path.join(root, f), pkg_dir)
            exts.append(Extension(rel[:-3].replace(os.sep, '.'), [rel]))

    class build_py(_build_py):
        """Install only the modules listed in keep_py as .py (everything else comes from the extension modules)."""
        def find_package_modules(self, package, package_dir):
            return [m for m in super().find_package_modules(package, package_dir) if m[1] in keep_py]

    return dict(ext_modules=cythonize(exts, compiler_directives={'language_level': '3', 'embedsignature': True}, build_dir=os.path.join(pkg_dir, 'cython_build'), quiet=True),
                cmdclass={'build_py': build_py})
