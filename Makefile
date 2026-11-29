# Build the iOS app with Theos (works on macOS and Linux/WSL).
THEOS ?= $(HOME)/theos
TARGET := iphone:clang:latest:16.0
ARCHS := arm64 arm64e

ifeq ($(shell uname -s),Linux)
ARCHS := arm64
PATH := $(THEOS)/toolchain/linux/host/bin:$(PATH)
TARGET_CODESIGN ?= $(THEOS)/toolchain/linux/iphone/bin/ldid
TARGET_CODESIGN_FLAGS ?= -S
SWIFTBINPATH ?= $(THEOS)/toolchain/linux/iphone/bin
endif

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = ThreeOneOSFive

ThreeOneOSFive_SWIFTFILES = \
	ThreeOneOSFive/App.swift \
	ThreeOneOSFive/ContentView.swift \
	$(wildcard ThreeOneOSFive/helpers/*.swift) \
	$(wildcard ThreeOneOSFive/views/*.swift)

ThreeOneOSFive_CFILES = \
	$(wildcard ThreeOneOSFive/exploit/*.c) \
	$(wildcard ThreeOneOSFive/exploit/*.m) \
	$(wildcard ThreeOneOSFive/kexploit/*.m) \
	$(wildcard ThreeOneOSFive/helpers/*.m)

ThreeOneOSFive_FILES = $(ThreeOneOSFive_SWIFTFILES) $(ThreeOneOSFive_CFILES)
ThreeOneOSFive_SWIFT_BRIDGING_HEADER = ThreeOneOSFive/ThreeOneOSFive-Bridging-Header.h
ThreeOneOSFive_SWIFTFLAGS = -swift-version 5
ThreeOneOSFive_FRAMEWORKS = UIKit SwiftUI Foundation CoreGraphics
ThreeOneOSFive_LDFLAGS = -lz
ThreeOneOSFive_CFLAGS = -fobjc-arc \
	-IThreeOneOSFive -IThreeOneOSFive/exploit -IThreeOneOSFive/kexploit -IThreeOneOSFive/helpers \
	-Wno-error=deprecated-declarations -Wno-error=unused-variable \
	-Wno-error=unused-but-set-variable -Wno-error=unused-function \
	-Wno-error=incompatible-pointer-types-discards-qualifiers
ThreeOneOSFive_RESOURCE_FILES = \
	ThreeOneOSFive/Info.plist \
	ThreeOneOSFive/en.lproj \
	ThreeOneOSFive/vi.lproj \
	ThreeOneOSFive/zh-Hans.lproj \
	ThreeOneOSFive/views/HoangXuanTuAssets

include $(THEOS)/makefiles/application.mk

.RECIPEPREFIX := >

after-all::
>@python3 scripts/install_app_icon.py --bundle "$(THEOS_OBJ_DIR)/$(APPLICATION_NAME).app"
>@echo "Created $(THEOS_OBJ_DIR)/$(APPLICATION_NAME).app"
