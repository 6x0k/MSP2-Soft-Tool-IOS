# 6x0k Space — jailbreak app (.deb) build
# Requires Theos: https://theos.dev  (see .github/workflows/build-deb.yml)

export TARGET = iphone:clang:latest:14.0
export ARCHS = arm64

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = XbSpace

XbSpace_FILES = main.m AppDelegate.m XbWebViewController.m XbBridge.m
XbSpace_FRAMEWORKS = UIKit Foundation WebKit
XbSpace_CFLAGS = -fobjc-arc
XbSpace_INSTALL_PATH = /Applications
XbSpace_RESOURCE_DIRS = Resources

include $(THEOS_MAKE_PATH)/application.mk
