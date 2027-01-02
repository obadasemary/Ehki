# Release Ehki

For the maintainer. Nobody else can sign Ehki or its updates.

## Once

1. **A Developer ID Application certificate** for your team in the Keychain. If you have several with the same name, the team ID tells them apart: the script signs only with the one certificate of the team you give, and stops if there are none or several.
2. **A notary profile.** Make an app-specific password at [account.apple.com](https://account.apple.com), then run this and paste the password when asked. It is kept in the Keychain, not here.

   ```
   xcrun notarytool store-credentials <profile> --apple-id <your Apple ID> --team-id <team ID>
   ```

3. **[uv](https://docs.astral.sh/uv)**, which runs the tool that lays out the disk image.
4. **The update key** in the Keychain. It was made once with Sparkle's `generate_keys`, under the account `io.github.obadasemary.ehki`. Keep a copy somewhere safe outside this repository: without it, people who have Ehki can never be updated.

## Try it first

```
make engines
make test
make release TEAM=<team ID> VERSION=0.1.0 DRY_RUN=1
```

The dry run builds, signs, checks every program inside, makes the download, signs the update and writes its entry, all in `build/release-dry-run`. It does not send the app to Apple or publish anything. macOS may ask once to let Sparkle's tools use the update key. They must answer within a minute, or the script stops.

Add `TIMESTAMP=1` to also get Apple's date on each signature, as a real release does. That sends Apple a fingerprint of each signature, not the app.

## Release

1. Be on `main`, with everything committed and pushed. The script refuses anything else uncommitted.
2. Run `make test`.
3. Build it and have Apple check it. This sends the app to Apple and waits, usually a few minutes:

   ```
   make release TEAM=<team ID> PROFILE=<profile> VERSION=0.1.0
   ```

   The build number is the number of commits, so it always grows.
4. Open `build/release/Ehki-0.1.0.dmg` on a Mac that never had Ehki. Drag Ehki to Applications and open it: it should ask for the language and the look. Dictate once. Opened straight from the disk image, it should move itself to Applications.

People download the `.dmg`. The `.zip` is what installed copies use to update themselves.

## Publish

Do these in order. People's copies read `appcast.xml` from `main`, so the download has to be there first.

1. Tag the commit that was built, and put the zip on GitHub with its notes:

   ```
   git tag v0.1.0
   git push origin v0.1.0
   gh release create v0.1.0 build/release/Ehki-0.1.0.dmg build/release/Ehki-0.1.0.zip --verify-tag --title "Ehki 0.1.0" --notes-file <notes>
   ```

2. Download both again from the release page and check that they are the same files:

   ```
   for file in Ehki-0.1.0.dmg Ehki-0.1.0.zip; do
     curl -fsSL https://github.com/obadasemary/Ehki/releases/download/v0.1.0/$file | cmp - build/release/$file
   done
   ```

3. Copy `build/release/appcast.xml` over `appcast.xml`, commit it and push. Ehki starts offering the update within a day.
4. In an older copy of Ehki, choose **Check for updates…** and let it update.

For the first release, also change the line in `README.md` and `README.ar.md` that says there is no ready download.

## If something goes wrong

| What you see | What to do |
| --- | --- |
| Apple did not accept it | Read the log the script prints. Each line names the file and the reason |
| `syspolicy_check` says "Gatekeeper rejected this file" | Ignore it. On macOS 26 it says this even about an empty app that is signed correctly. Apple's answer is the one that counts |
| A bad version is already out | Take its entry out of `appcast.xml` and push. Then release a higher version: Sparkle never goes back |
