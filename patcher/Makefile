# Skytok Patcher — SwiftUI app built with Theos on Linux/WSL.
# Toolchain + OpenSSL: scripts/setup-toolchain.sh (once). Build: scripts/build-patcher.sh.
PATCHER_DEPS ?= $(HOME)/patcher-deps
SDKBINPATH := $(PATCHER_DEPS)/swift-tc/linux/iphone/bin
SWIFTBINPATH := $(SDKBINPATH)
OPENSSL_DIR ?= $(PATCHER_DEPS)/openssl-ios

TARGET := iphone:clang:15.6:15.0
ARCHS = arm64
PACKAGE_FORMAT = ipa
INSTALL_TARGET_PROCESSES = SkytokPatcher

include $(THEOS)/makefiles/common.mk

ZSIGN = vendor/zsign/src
MINIZIP = $(ZSIGN)/third-party/minizip
# 1.4.0: zstd 1.5.7 (BSD, vendor/zstd), decompressor only: SkyStore's app updates are `zstd --patch-from` deltas.
ZSTD = vendor/zstd/lib

APPLICATION_NAME = SkytokPatcher

SkytokPatcher_FILES = $(shell find Sources -name '*.swift') \
	Bridge/ZSignBridge.cpp Bridge/DebPackage.cpp \
	$(filter-out $(ZSIGN)/zsign.cpp,$(wildcard $(ZSIGN)/*.cpp)) \
	$(wildcard $(ZSIGN)/common/*.cpp) \
	$(MINIZIP)/ioapi.c $(MINIZIP)/unzip.c $(MINIZIP)/zip.c \
	$(wildcard $(ZSTD)/common/*.c) $(wildcard $(ZSTD)/decompress/*.c)

SkytokPatcher_SWIFT_BRIDGING_HEADER = Bridge/SkytokPatcher-Bridging-Header.h
SkytokPatcher_SWIFTFLAGS = -IBridge
# Third-party C/C++ is built as-is; its warnings are not ours to fix.
SkytokPatcher_CFLAGS = -IBridge -I$(ZSIGN) -I$(ZSIGN)/common -I$(MINIZIP) -I$(OPENSSL_DIR)/include -I$(ZSTD) \
	-DNOCRYPT -DNOUNCRYPT -DZSTD_DISABLE_ASM -DZSTD_LEGACY_SUPPORT=0 -DZSTD_TRACE=0 -Wno-everything
# No -std here: Theos forwards CCFLAGS to swiftc via -Xcc and the ObjC bridging-header PCH rejects it.
SkytokPatcher_CCFLAGS = 
SkytokPatcher_LDFLAGS = $(OPENSSL_DIR)/lib/libcrypto.a -lz -lc++
SkytokPatcher_FRAMEWORKS = UIKit SwiftUI Security Network CryptoKit UniformTypeIdentifiers PhotosUI BackgroundTasks UserNotifications
SkytokPatcher_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
