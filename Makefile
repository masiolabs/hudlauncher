SOURCES := $(shell find Sources -name "*.swift")
# The oldest macOS the app runs on, and the slices of the universal binary (package.sh uses the same values).
MACOS_MIN := 14.0
ARCHS := arm64 x86_64

.PHONY: all build install run package deploy install-dmg test clean

all: build

build: bin/HUDLauncher

bin/HUDLauncher: $(SOURCES)
	mkdir -p bin/slices
	for arch in $(ARCHS); do \
		swiftc $(SOURCES) -target $$arch-apple-macos$(MACOS_MIN) -o bin/slices/HUDLauncher-$$arch -O || exit 1; \
	done
	lipo -create $(foreach arch,$(ARCHS),bin/slices/HUDLauncher-$(arch)) -output bin/HUDLauncher

install: build
	mkdir -p ~/.local/bin
	cp bin/HUDLauncher ~/.local/bin/HUDLauncher

run: build
	./bin/HUDLauncher

package:
	chmod +x package.sh
	./package.sh

deploy: package install-dmg

# Installs build/HUDLauncher.dmg as it is, without rebuilding (installs exactly the released artifact).
# Versions before 1.6 were called CyberLauncher: that app is quit and removed too (same bundle id, one app).
install-dmg:
	echo "🚀 Deploying..."
	# 1. Kill running instance
	killall HUDLauncher CyberLauncher || true
	# 2. Mount and Install
	hdiutil attach build/HUDLauncher.dmg
	# Replace, not merge: leftovers of the old bundle would break the code signature
	rm -rf "/Applications/HUD Launcher.app" /Applications/CyberLauncher.app
	cp -R "/Volumes/HUD Launcher/HUD Launcher.app" /Applications/
	hdiutil detach "/Volumes/HUD Launcher"
	# 3. Launch
	open "/Applications/HUD Launcher.app"
	echo "✅ HUD Launcher installed to Applications and launched!"

test:
	swift test -Xswiftc -plugin-path -Xswiftc $$(dirname $$(dirname $$(xcrun --find swift)))/lib/swift/host/plugins/testing

clean:
	rm -rf bin build .build
