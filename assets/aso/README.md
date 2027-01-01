# App Store screenshots

The source captures are in `fastlane/screenshots`. Keep those originals when updating the headlines. The two sizes need matching screenshots for all four locales.

From the repository root on macOS, run the following commands to render the App Store cards and web previews, then check the images and metadata.

```sh
swift assets/aso/StoreCards.swift
swift assets/aso/StoreCards.swift --web
python3 assets/aso/check.py
python3 assets/seo/check.py
node assets/seo/difference.test.mjs
```

The complete PNG sets are written to `.build/aso/screenshots/<locale>/`. Use the five large cards for 6.9-inch displays and the five medium cards for 6.3-inch displays, in numeric order. The JPEG previews belong to the website only. The map is third in this sequence. All displayed readings are simulated.

The localized fields in `fastlane/metadata` are release inputs. Publishing the website does not update App Store Connect. Set release notes to match the actual build when creating a release.
