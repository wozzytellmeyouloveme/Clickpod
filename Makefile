export TARGET = iphone:clang:latest:7.0
export ARCHS = armv7 arm64

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = ClickPod

ClickPod_FILES = main.m AppDelegate.m PlayerViewController.m
ClickPod_FRAMEWORKS = UIKit CoreGraphics AVFoundation MediaPlayer
ClickPod_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/application.mk
