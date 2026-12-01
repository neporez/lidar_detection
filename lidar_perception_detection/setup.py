import os, sys
from setuptools import find_packages, setup
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools', 'binary'))
from binary_build import binary_kwargs   # LIDAR_DETECTION_BINARY=1 -> Cython-compiled modules, no .py installed

package_name = 'lidar_perception_detection'
PKG_DIR = os.path.dirname(os.path.abspath(__file__))

setup(
    name=package_name,
    version='0.0.0',
    packages=find_packages(exclude=['test']),
    package_data={package_name: ['cfgs/kriso_models/*.yaml', 'cfgs/ckpt/*.pth', 'cfgs/ckpt/SHA256SUMS']},   # model config + checkpoints travel with the package (non-symlink / compiled installs)
    include_package_data=True,
    data_files=[
        ('share/ament_index/resource_index/packages',
            ['resource/' + package_name]),
        ('share/' + package_name, ['package.xml']),
        ('share/' + package_name + '/config', ['config/ouster_metadata.json']),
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
            'lidar_detection_node = lidar_perception_detection.detection_node:main',
            'ouster_packet_node = lidar_perception_detection.ouster_packet_node:main',
            'extract_ouster_metadata = lidar_perception_detection.ouster_metadata_tool:main',
            'play_bag = lidar_perception_detection.play_bag_tool:main',
        ],
    },
    **binary_kwargs(PKG_DIR, package_name),
)
