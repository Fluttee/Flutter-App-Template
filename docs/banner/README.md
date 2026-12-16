# README banner

`banner.png` (2560 x 720) is the image at the top of the main README,
rendered from `banner.html`. A new app deletes this folder.

1. The two screens come from `tool/screenshots.sh <device id>` on an iPhone
   simulator, light, then dark (`xcrun simctl ui <device id> appearance dark`).
   Scale `screenshots/ios/en/02-settings.png` (light) and `04-account.png`
   (dark) to 660 px wide, as `settings-light.png` and `account-dark.png`.
2. Render on a Mac (the text uses the system font), from this folder:

   ```sh
   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
     --headless --hide-scrollbars --force-device-scale-factor=2 \
     --window-size=1280,360 --screenshot=banner.png "file://$PWD/banner.html"
   ```
