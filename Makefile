# Build the iOS app with Theos (works on macOS and Linux/WSL).
THEOS ?= $(HOME)/theos
TARGET := iphone:clang:latest:16.0
ARCHS := arm64 arm64e

# App Group used by the merged worse_query extension route. Edit the identifier in
# ThreeOneOSFive/ThreeOneOSFive.entitlements (or at runtime in the sandbox console)
# to match the group your provisioning profile carries.
#
# This is the single source of the -S flag: Theos appends TARGET_CODESIGN_FLAGS to
# the ldid call, so defining it here keeps macOS and Linux/WSL builds identical.
# $(CURDIR) is the project root when theos runs, and unlike THEOS_PROJECT_DIR it is
# already defined here, so the path resolves correctly on both macOS and Linux.
ENTITLEMENTS = $(CURDIR)/ThreeOneOSFive/ThreeOneOSFive.entitlements
TARGET_CODESIGN_FLAGS = -S$(ENTITLEMENTS)

ifeq ($(shell uname -s),Linux)
ARCHS := arm64
PATH := $(THEOS)/toolchain/linux/host/bin:$(PATH)
TARGET_CODESIGN ?= $(THEOS)/toolchain/linux/iphone/bin/ldid
SWIFTBINPATH ?= $(THEOS)/toolchain/linux/iphone/bin
endif

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = ThreeOneOSFive

ThreeOneOSFive_SWIFTFILES = \
	ThreeOneOSFive/App.swift \
	ThreeOneOSFive/ContentView.swift \
	ThreeOneOSFive/helpers/BundledPatchData.generated.swift \
	$(filter-out ThreeOneOSFive/helpers/BundledPatchData.generated.swift,$(wildcard ThreeOneOSFive/helpers/*.swift)) \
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
	ThreeOneOSFive/zh-Hans.lproj

include $(THEOS)/makefiles/application.mk

.RECIPEPREFIX := >

ThreeOneOSFive/helpers/BundledPatchData.generated.swift: \
	scripts/generate_patch_data_resources.py \
	ThreeOneOSFive/views/Resources/PatchData.bundle/Assembly-CSharp-patch.bytes \
	ThreeOneOSFive/views/Resources/PatchData.bundle/localConfig.json \
	ThreeOneOSFive/views/Resources/PatchData.bundle/Tubebong.bpf
>python3 scripts/generate_patch_data_resources.py --output $@

after-all::
>@python3 scripts/install_app_icon.py --bundle "$(THEOS_OBJ_DIR)/$(APPLICATION_NAME).app"
>@python3 scripts/remove_legacy_patch_data.py --bundle "$(THEOS_OBJ_DIR)/$(APPLICATION_NAME).app"
>@echo "Created $(THEOS_OBJ_DIR)/$(APPLICATION_NAME).app"
