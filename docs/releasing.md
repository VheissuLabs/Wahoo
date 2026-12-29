# Preparing a release

Use a Mac with Xcode, a Developer ID Application identity and an Apple notarization profile in Keychain. The [Apple workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) explains how to create a profile with `xcrun notarytool store-credentials Wahoo`. Keep credentials in Keychain. Set `NOTARY_PROFILE` if you use a different profile, and `DEVELOPER_ID` to select a specific identity if more than one is installed.

Update the feature guide in the same commit as any behavior change. Add a short entry to [What changed](changes.md) and include any configuration compatibility notes. Run `make reference` when defaults, shortcut IDs or command names change. Review the generated diff. The test suite checks those files against the app and decodes the JSON examples in the README and guides.

Review [the permissions guide](trust.md) against the release code whenever a change affects access, stored data, local commands, networking, or what happens on another app's behalf.

Update both version fields in `Info.plist` and the download links in the README. Remove any unreleased-build notice for the version you are publishing. Review the [compatibility matrix](compatibility.md). Run the tests on an ordinary desktop with another desktop available.

Use a native terminal for routine testing. Run the app on the host architecture and check the other architecture statically. Forcing a universal app to run its Intel code on Apple silicon can leave a Rosetta usage record and trigger an [App Update Required warning](troubleshooting.md#macos-says-app-update-required). Use a physical Intel Mac for Intel runtime testing when available. Record static and runtime results separately.

```sh
make test test-actions
make test-settings-live test-live test-outline test-tiler test-primary test-memory-live
xcrun swift-format lint --strict *.swift Tests/*.swift Tools/*.swift
```

### Optional clean guest check

Run `make guest-smoke` on the host. Copy `.cache/WahooGuestSmoke.zip` and the release candidate into an existing clean, single-display macOS 26 or 27 guest. Install Wahoo, approve its Accessibility access in the guest and leave the default Pinwheel settings in place. Close other windows. Unzip and launch **WahooGuestSmoke** in the guest.

The helper creates two overlapping windows, adds a third and closes it. Each stage must settle into nonoverlapping tiles covering at least 80% of the usable display within 12 seconds. It checks its own windows without Accessibility access. Record the result and macOS version. On failure, reproduce with two regular windows and copy the support summary. For automation, run the helper executable with `--quiet` on an empty guest desktop and check its exit status. The host suite tests only the geometry checks.

For updated screenshots, run `mkdir -p .cache/previews && .cache/settings-tests .cache/previews` from the project root after `make test`. This renders the Settings panes in both appearances using the test model. Review the screenshots for personal data, legibility and clipping before replacing the matching images in `docs/`. The filenames in `docs/` use lowercase letters.

The installer uses dmgbuild as a packaging tool. Wahoo itself has no Python dependency.

```sh
python3 -m venv .cache/packaging
.cache/packaging/bin/python -m pip install 'dmgbuild==1.6.7'
export PATH="$PWD/.cache/packaging/bin:$PATH"
Tools/release.sh all
```

You can also run each stage separately.

1. `build` compiles a universal app for the minimum macOS version in the plist. It copies the [MIT License](../LICENSE) into `Contents/Resources/LICENSE` before signing with the hardened runtime and a secure timestamp. Verification compares the bundled license with the repository copy at each stage. The local development bundle identifier and signing overrides are ignored.
2. `archive` submits the app to Apple, staples its ticket, checks Gatekeeper and creates a ZIP containing the stapled app.
3. `image` makes a Finder disk image, signs it, obtains its own notarization ticket and writes `dist/SHA256SUMS`.

The build checks every Mach-O file, including nested helpers and frameworks, for both arm64 and x86_64. To repeat the check on any release copy without launching it, run

```sh
Tools/verify-universal.sh dist/Wahoo.app
```

Before publishing, mount the DMG read-only and unpack the ZIP into a separate directory. Run the same architecture check on both apps. Verify each copy with `codesign --verify --strict --all-architectures` and `xcrun stapler validate`. Verify the Finder link points to Applications and run `syspolicy_check distribution` on both copies. Check the signed bundle’s scripts with `.cache/native-controls --test-scripts dist/Wahoo.app` using a test binary built from this revision. It makes an isolated test copy. The development app in the working tree stays separate from release artifacts.

Confirm **General → Updates** identifies the direct download and the installed cask correctly. Local builds from `make` carry the `WahooDevelopmentBuild` marker and should identify themselves as development copies. A release must omit the marker.

Publish the two versioned archives and `SHA256SUMS` on the GitHub release tagged `v<version>`. Download the public assets and run `shasum -a 256 -c SHA256SUMS` in their directory. Compare this file with `dist/SHA256SUMS` from the release build.

## Homebrew

Update `Casks/wahoo.rb` in [VheissuLabs/homebrew-tap](https://github.com/VheissuLabs/homebrew-tap) with the new version and the SHA-256 of the **stapled DMG**. Use `depends_on macos: :tahoe` for the macOS 26 minimum in `Info.plist`. Update the installation requirements in the README to match the new download. Preserve the user's configuration directory during uninstall and zap.

Check the cask with `brew style Casks/wahoo.rb` from the tap directory. After pushing, verify `brew livecheck --cask vheissulabs/tap/wahoo` and `brew audit --cask --online vheissulabs/tap/wahoo` against a current copy of the tap. Test `brew install --cask vheissulabs/tap/wahoo` on a Mac without an existing Wahoo installation.
