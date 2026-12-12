// The slice of the GLFW interface this game calls; src/win/window.zig implements it on Win32, so Windows builds need no GLFW.
#pragma once
typedef struct GLFWwindow GLFWwindow;
typedef struct GLFWcursor GLFWcursor;
typedef struct GLFWimage { int width; int height; unsigned char *pixels; } GLFWimage;
typedef void (*GLFWerrorfun)(int, const char *);
typedef void (*GLFWkeyfun)(GLFWwindow *, int, int, int, int);
typedef void (*GLFWmousebuttonfun)(GLFWwindow *, int, int, int);
typedef void (*GLFWscrollfun)(GLFWwindow *, double, double);
typedef void (*GLFWcharfun)(GLFWwindow*, unsigned int);
typedef void (*GLFWframebuffersizefun)(GLFWwindow *, int, int);
typedef void (*GLFWcursorenterfun)(GLFWwindow *, int);
typedef void (*GLFWwindowfocusfun)(GLFWwindow *, int);
int glfwInit(void);
void glfwTerminate(void);
GLFWerrorfun glfwSetErrorCallback(GLFWerrorfun f);
void glfwWindowHint(int hint, int value);
GLFWwindow *glfwCreateWindow(int w, int h, const char *title, void *monitor, GLFWwindow *share);
void glfwDestroyWindow(GLFWwindow *w);
int glfwWindowShouldClose(GLFWwindow *w);
void glfwPollEvents(void);
void glfwWaitEvents(void);
GLFWkeyfun glfwSetKeyCallback(GLFWwindow *w, GLFWkeyfun f);
GLFWmousebuttonfun glfwSetMouseButtonCallback(GLFWwindow *w, GLFWmousebuttonfun f);
GLFWscrollfun glfwSetScrollCallback(GLFWwindow *w, GLFWscrollfun f);
GLFWcharfun glfwSetCharCallback(GLFWwindow*, GLFWcharfun);
GLFWframebuffersizefun glfwSetFramebufferSizeCallback(GLFWwindow *w, GLFWframebuffersizefun f);
GLFWcursorenterfun glfwSetCursorEnterCallback(GLFWwindow *w, GLFWcursorenterfun f);
GLFWwindowfocusfun glfwSetWindowFocusCallback(GLFWwindow *w, GLFWwindowfocusfun f);
void glfwSetInputMode(GLFWwindow *w, int mode, int value);
GLFWcursor *glfwCreateCursor(const GLFWimage *image, int xhot, int yhot);
void glfwDestroyCursor(GLFWcursor *cursor);
void glfwSetCursor(GLFWwindow *window, GLFWcursor *cursor);
void glfwGetFramebufferSize(GLFWwindow *w, int *x, int *y);
void glfwGetWindowSize(GLFWwindow *w, int *x, int *y);
void glfwGetCursorPos(GLFWwindow *w, double *x, double *y);
int glfwGetMouseButton(GLFWwindow *w, int button);
int glfwGetWindowAttrib(GLFWwindow *w, int attrib);
const char *glfwGetClipboardString(GLFWwindow *w);
void glfwSetClipboardString(GLFWwindow *w, const char *text);
const char **glfwGetRequiredInstanceExtensions(unsigned int *count);
VkResult glfwCreateWindowSurface(VkInstance instance, GLFWwindow *w, const VkAllocationCallbacks *a, VkSurfaceKHR *out);
#define GLFW_FALSE 0
#define GLFW_RELEASE 0
#define GLFW_PRESS 1
#define GLFW_REPEAT 2
#define GLFW_MOUSE_BUTTON_LEFT 0
#define GLFW_MOUSE_BUTTON_RIGHT 1
#define GLFW_FOCUSED 0x00020001
#define GLFW_VISIBLE 0x00020004
#define GLFW_HOVERED 0x0002000B
#define GLFW_CLIENT_API 0x00022001
#define GLFW_NO_API 0
#define GLFW_CURSOR 0x00033001
#define GLFW_CURSOR_NORMAL 0x00034001
#define GLFW_CURSOR_HIDDEN 0x00034002
#define GLFW_KEY_SPACE 32
#define GLFW_KEY_0 48
#define GLFW_KEY_1 49
#define GLFW_KEY_A 65
#define GLFW_KEY_B 66
#define GLFW_KEY_C 67
#define GLFW_KEY_D 68
#define GLFW_KEY_E 69
#define GLFW_KEY_F 70
#define GLFW_KEY_G 71
#define GLFW_KEY_BACKSPACE 259
#define GLFW_KEY_J 74
#define GLFW_KEY_O 79
#define GLFW_KEY_L 76
#define GLFW_KEY_P 80
#define GLFW_KEY_Q 81
#define GLFW_KEY_R 82
#define GLFW_KEY_S 83
#define GLFW_KEY_T 84
#define GLFW_KEY_V 86
#define GLFW_KEY_W 87
#define GLFW_KEY_X 88
#define GLFW_KEY_Y 89
#define GLFW_KEY_Z 90
#define GLFW_KEY_ESCAPE 256
#define GLFW_KEY_ENTER 257
#define GLFW_KEY_TAB 258
#define GLFW_KEY_RIGHT 262
#define GLFW_KEY_LEFT 263
#define GLFW_KEY_DOWN 264
#define GLFW_KEY_UP 265
#define GLFW_KEY_F1 290
#define GLFW_KEY_F2 291
#define GLFW_KEY_F3 292
#define GLFW_KEY_F4 293
#define GLFW_KEY_LEFT_CONTROL 341
#define GLFW_KEY_LEFT_ALT 342
#define GLFW_KEY_LEFT_SUPER 343
