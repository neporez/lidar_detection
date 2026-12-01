import os, sys
from setuptools import find_packages, setup
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools', 'binary'))
from binary_build import binary_kwargs   # LIDAR_DETECTION_BINARY=1 -> Cython-compiled modules, no .py installed

package_name = 'lidar_perception_viz'
PKG_DIR = os.path.dirname(os.path.abspath(__file__))

setup(
    name=package_name,
    version='0.0.0',
    packages=find_packages(exclude=['test']),
    data_files=[
        ('share/ament_index/resource_index/packages',
            ['resource/' + package_name]),
        ('share/' + package_name, ['package.xml']),
    ],
    install_requires=['setuptools'],
    zip_safe=True,
    maintainer='rain',
    maintainer_email='rain@todo.todo',
    description='TODO: Package description',
    license='TODO: License declaration',
    extras_require={
        'test': [
            'pytest',
        ],
    },
    entry_points={
        'console_scripts': [
            'marker_publisher_node = lidar_perception_viz.marker_publisher_node:main',
            'detection_marker_node = lidar_perception_viz.detection_marker_node:main',
        ],
    },
    **binary_kwargs(PKG_DIR, package_name),
)
