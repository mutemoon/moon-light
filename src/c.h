#define VK_ENABLE_BETA_EXTENSIONS // portability-subset feature struct
#include <vulkan/vulkan.h>
#if !defined(__APPLE__) || !(defined(TARGET_OS_IPHONE) && TARGET_OS_IPHONE)
#ifndef MOON_IOS
#define GLFW_INCLUDE_NONE
#include <GLFW/glfw3.h>
#endif
#endif
