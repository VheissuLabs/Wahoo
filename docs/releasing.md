# Preparing a release

Use a Mac with Xcode, a Developer ID Application identity and an Apple notarization profile in Keychain. The [Apple workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) explains how to create a profile with `xcrun notarytool store-credentials Wahoo`. Keep credentials in Keychain. Set `NOTARY_PROFILE` if you use a different profile, and `DEVELOPER_ID` to select a specific identity if more than one is installed.

Update both version fields in `Info.plist` and the download links in the README. Run the tests on an ordinary desktop with another desktop available.

```sh
make test
make test-settings-live test-live test-tiler
xcrun swift-format lint --strict *.swift Tests/*.swift Tools/*.swift
```

The installer uses dmgbuild as a packaging tool. Wahoo itself has no Python dependency.

```sh
python3 -m venv .cache/packaging
.cache/packaging/bin/python -m pip install 'dmgbuild==1.6.7'
export PATH="$PWD/.cache/packaging/bin:$PATH"
Tools/release.sh all
```

You can also run each stage separately.

1. `build` compiles a universal app for the minimum macOS version in the plist. It signs with the hardened runtime and a secure timestamp. The local development bundle identifier and signing overrides are ignored.
2. `archive` submits the app to Apple, staples its ticket, checks Gatekeeper and creates a ZIP containing the stapled app.
3. `image` makes a Finder disk image, signs it, obtains its own notarization ticket and writes `dist/SHA256SUMS`.

Before publishing, mount the DMG read-only and unpack the ZIP into a separate directory. Verify the app in each copy with `codesign --verify --strict --all-architectures` and `xcrun stapler validate`. The development copy in the working tree is never a release artifact.

Publish the two versioned archives and `SHA256SUMS` on the GitHub release tagged `v<version>`. Download the public assets and run `shasum -a 256 -c SHA256SUMS` in their directory.
