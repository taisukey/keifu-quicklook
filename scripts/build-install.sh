#!/bin/zsh
# Build Keifu QuickLook (ad-hoc signing) and install it for the
# current user: app to ~/Applications, extension registered.
# For a signed build, open the project in Xcode, set your own
# development team, and build the KeifuQuickLook scheme instead.
set -e
cd "$(dirname "$0")/.."
DERIVED=/tmp/keifu-quicklook-build
APP="$DERIVED/Build/Products/Release/KeifuQuickLook.app"

echo "-- building (Release, ad-hoc signing)"
xcodebuild -project KeifuQuickLook.xcodeproj -scheme KeifuQuickLook \
  -configuration Release -derivedDataPath "$DERIVED" \
  CODE_SIGN_IDENTITY=- build | tail -2

echo "-- installing to ~/Applications"
rm -rf ~/Applications/KeifuQuickLook.app
cp -R "$APP" ~/Applications/
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/KeifuQuickLook.app
pluginkit -a ~/Applications/KeifuQuickLook.app/Contents/PlugIns/KeifuQuickLookPreview.appex
pluginkit -e use -i com.studiotico.keifuquicklook.quicklook
qlmanage -r >/dev/null 2>&1 || true
qlmanage -r cache >/dev/null 2>&1 || true
echo "-- registered:"
pluginkit -m -i com.studiotico.keifuquicklook.quicklook
echo "done. If the preview does not appear, enable Keifu QuickLook in"
echo "System Settings > General > Login Items & Extensions > Quick Look."
