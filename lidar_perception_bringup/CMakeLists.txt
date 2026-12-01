cmake_minimum_required(VERSION 3.8)
project(lidar_perception_bringup)

if(CMAKE_COMPILER_IS_GNUCXX OR CMAKE_CXX_COMPILER_ID MATCHES "Clang")
  add_compile_options(-Wall -Wextra -Wpedantic)
endif()

# find dependencies
find_package(ament_cmake REQUIRED)
# uncomment the following section in order to fill in
# further dependencies manually.
# find_package(<dependency> REQUIRED)

# LIDAR_DETECTION_BINARY=ON (colcon build --cmake-args -DLIDAR_DETECTION_BINARY=ON): the compiled distribution installs only the
# XML launch files (launch/*.launch.xml), no Python launch sources. Default OFF: everything in launch/ is installed as before.
option(LIDAR_DETECTION_BINARY "install only the XML launch files (compiled distribution)" OFF)
if(LIDAR_DETECTION_BINARY)
  install(DIRECTORY launch DESTINATION share/${PROJECT_NAME} FILES_MATCHING PATTERN "*.launch.xml")
else()
  install(DIRECTORY launch DESTINATION share/${PROJECT_NAME})
endif()
install(DIRECTORY
  config
  rviz2
  DESTINATION share/${PROJECT_NAME}
)

if(BUILD_TESTING)
  find_package(ament_lint_auto REQUIRED)
  # the following line skips the linter which checks for copyrights
  # comment the line when a copyright and license is added to all source files
  set(ament_cmake_copyright_FOUND TRUE)
  # the following line skips cpplint (only works in a git repo)
  # comment the line when this package is in a git repo and when
  # a copyright and license is added to all source files
  set(ament_cmake_cpplint_FOUND TRUE)
  ament_lint_auto_find_test_dependencies()
endif()

ament_package()
