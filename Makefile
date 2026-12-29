app?=Wahoo.app
signing_identity?=$(shell cat .signing-identity 2>/dev/null || echo -)
local_bundle_id?=$(shell cat .local-bundle-id 2>/dev/null)
bin=$(app)/Contents/MacOS/Wahoo
minimum := $(shell plutil -extract LSMinimumSystemVersion raw Info.plist)
target := -target $(shell uname -m)-apple-macosx$(minimum)
flags=-module-cache-path .cache -swift-version 5 $(target)
.PHONY: all test
all: $(bin)
Bridge.o: Bridge.m Bridge.h Info.plist Makefile
	clang $(target) -fobjc-arc -Wall -c Bridge.m -o $@
.cache/Wahoo.icns: Tools/Icon.swift
	mkdir -p .cache
	swift $(flags) Tools/Icon.swift .cache/Wahoo.iconset
	iconutil -c icns -o $@ .cache/Wahoo.iconset
$(bin): *.swift .cache/Wahoo.icns Bridge.o Bridge.h Info.plist Makefile LICENSE Tools/raycast.sh docs/wahoo.png $(wildcard .signing-identity .local-bundle-id)
	mkdir -p $(@D)
	cp Info.plist $(app)/Contents/
	@plutil -replace WahooDevelopmentBuild -bool YES $(app)/Contents/Info.plist
ifneq ($(strip $(local_bundle_id)),)
	@plutil -replace CFBundleIdentifier -string "$(local_bundle_id)" $(app)/Contents/Info.plist
endif
	mkdir -p $(app)/Contents/Resources
	cp .cache/Wahoo.icns LICENSE $(app)/Contents/Resources/
	swiftc $(flags) -import-objc-header Bridge.h *.swift Bridge.o -o $@
	Tools/raycast.sh "$(app)"
	@codesign --force --timestamp=none --sign "$(signing_identity)" $(app)
layoutSources=Strip.swift Layout.swift PrimaryPane.swift Rules.swift TileEngine.swift WorkspaceLayout.swift Spaces.swift DisplayChanges.swift DisplayMove.swift
test: Bridge.o test-controls test-settings test-universal test-memory test-guest-geometry
	mkdir -p .cache
	swiftc $(flags) $(layoutSources) Tests/PrimaryLayouts.swift Tests/main.swift -o .tests
	./.tests
	clang $(target) -I. -fobjc-arc -Wall -framework AppKit -framework Carbon -framework ApplicationServices Tests/Hotkeys.m Bridge.o -o .cache/hotkey-tests
	.cache/hotkey-tests

.PHONY: test-memory
test-memory: .cache/workspace-tests
	.cache/workspace-tests
.cache/workspace-tests: $(layoutSources) WorkspaceStore.swift WorkspaceMemory.swift Tests/WorkspaceTests.swift Makefile
	mkdir -p .cache
	swiftc $(flags) $(layoutSources) WorkspaceStore.swift WorkspaceMemory.swift Tests/WorkspaceTests.swift -o $@

.PHONY: test-universal
test-universal:
	Tests/Universal.sh

.PHONY: test-live
test-live: Bridge.o
	mkdir -p .cache
	swiftc $(flags) -import-objc-header Bridge.h Layout.swift Spaces.swift WorkspaceEvents.swift Tests/LiveSpaces.swift Bridge.o -o .cache/live-spaces
	.cache/live-spaces

core=$(filter-out main.swift Controls.swift,$(wildcard *.swift))
engine=$(filter-out %Settings.swift SettingsWindow.swift Preferences.swift Configuration.swift,$(core))
liveapp=.cache/LiveTiler.app/Contents
livebin=$(liveapp)/MacOS/LiveTiler
$(livebin): $(engine) Bridge.o Bridge.h Info.plist Tests/LiveTiler.swift Tests/LiveWorkspace.swift Makefile
	mkdir -p $(@D)
	sed -e 's/Wahoo/LiveTiler/g' -e 's/com.vheissulabs.wahoo/com.vheissulabs.livetiler/g' Info.plist > $(liveapp)/Info.plist
	swiftc $(flags) -import-objc-header Bridge.h $(engine) Tests/LiveTiler.swift Tests/LiveWorkspace.swift Bridge.o -o $@

.PHONY: test-outline test-tiler test-primary test-memory-live test-memory-follow-live
test-outline: $(livebin)
	$(livebin) --outline
test-tiler: $(livebin)
	$(livebin)
test-primary: $(livebin)
	$(livebin) --primary-layouts
test-memory-live: $(livebin)
	$(livebin) --workspace-memory
# Explicitly opt in. This test changes focus and switches desktops.
test-memory-follow-live: $(livebin)
	$(livebin) --workspace-follow

.PHONY: replay
replay: .cache/native-controls
	@.cache/native-controls --replay

.PHONY: test-controls
test-controls: .cache/native-controls
	.cache/native-controls
.cache/native-controls: $(core) Controls.swift Bridge.h Bridge.o Tests/NativeControls.swift Tests/DiagnosticReplay.swift Tests/RaycastTests.swift Makefile
	mkdir -p .cache
	swiftc $(flags) -import-objc-header Bridge.h $(core) Controls.swift Tests/NativeControls.swift Tests/DiagnosticReplay.swift Tests/RaycastTests.swift Bridge.o -o $@

.PHONY: test-actions
test-actions: $(bin) .cache/native-controls
	cmp LICENSE "$(app)/Contents/Resources/LICENSE"
	.cache/native-controls --test-scripts "$(app)"

.PHONY: test-settings
test-settings: .cache/settings-tests
	.cache/settings-tests
.cache/settings-tests: $(core) Bridge.h Bridge.o Tests/Settings.swift Tests/ConfigurationTests.swift Tests/Documentation.swift Makefile
	mkdir -p .cache
	swiftc $(flags) -import-objc-header Bridge.h $(core) Tests/Settings.swift Tests/ConfigurationTests.swift Tests/Documentation.swift Bridge.o -o $@

.PHONY: reference
reference: .cache/settings-tests
	.cache/settings-tests --write-reference

.PHONY: test-settings-live
.cache/settings-probe: Tests/SettingsProbe.swift Makefile
	mkdir -p .cache
	swiftc $(flags) Tests/SettingsProbe.swift -o $@
test-settings-live: .cache/settings-tests .cache/settings-probe
	.cache/settings-tests --interact

.PHONY: scroll-demo test-scroll probe-scroll
scroll-demo: .cache/scroll-demo
	.cache/scroll-demo
.cache/scroll-demo: Strip.swift Tools/Scroll/Demo.swift
	mkdir -p .cache
	swiftc $(flags) $^ -o $@
test-scroll: .cache/scroll-demo
	swiftc $(flags) Strip.swift Tests/Scroll.swift -o .cache/scroll-tests
	.cache/scroll-tests
	.cache/scroll-demo --smoke
probe-scroll: $(livebin)
	swiftc $(flags) Windows.swift Tools/Scroll/Probe.swift -o .cache/scroll-probe
	.cache/scroll-probe

.PHONY: scroll-app
scroll-app: .cache/scroll-demo .cache/Wahoo.icns Tools/Scroll/Info.plist
	mkdir -p .cache/Scroll.app/Contents/MacOS .cache/Scroll.app/Contents/Resources
	cp .cache/scroll-demo .cache/Scroll.app/Contents/MacOS/Scroll
	cp .cache/Wahoo.icns .cache/Scroll.app/Contents/Resources/
	cp Tools/Scroll/Info.plist .cache/Scroll.app/Contents/
	codesign --force --sign - .cache/Scroll.app

.PHONY: test-scroll-live
test-scroll-live: $(livebin)
	$(livebin) --scroll

# Transfer the resulting ZIP into a clean guest. Never run it automatically on the host.
.PHONY: guest-smoke test-guest-geometry
test-guest-geometry: .cache/WahooGuestSmoke.zip
	.cache/WahooGuestSmoke.app/Contents/MacOS/WahooGuestSmoke --self-test
guest-smoke: .cache/WahooGuestSmoke.zip
.cache/WahooGuestSmoke.zip: Tests/GuestSmoke.swift Makefile Info.plist
	mkdir -p .cache/WahooGuestSmoke.app/Contents/MacOS
	printf '%s\n' '{ CFBundleExecutable = WahooGuestSmoke; CFBundleIdentifier = "local.wahoo.guest-smoke"; CFBundlePackageType = APPL; }' > .cache/WahooGuestSmoke.app/Contents/Info.plist
	plutil -convert xml1 .cache/WahooGuestSmoke.app/Contents/Info.plist
	swiftc $(flags) -parse-as-library Tests/GuestSmoke.swift -o .cache/WahooGuestSmoke.app/Contents/MacOS/WahooGuestSmoke
	codesign --force --sign - .cache/WahooGuestSmoke.app
	ditto -c -k --keepParent .cache/WahooGuestSmoke.app $@
