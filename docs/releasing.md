# Release Ehki

For the maintainer. Nobody else can sign Ehki or its updates.

## Once

1. **A Developer ID Application certificate** for your team in the Keychain. If you have several with the same name, the team ID tells them apart: the script signs only with the one certificate of the team you give, and stops if there are none or several.
2. **A notary profile.** Make an app-specific password at [account.apple.com](https://account.apple.com), then run this and paste the password when asked. It is kept in the Keychain, not here.

   ```
   xcrun notarytool store-credentials <profile> --apple-id <your Apple ID> --team-id <team ID>
   ```

3. **[uv](https://docs.astral.sh/uv)**, which runs the tool that lays out the disk image.
4. **The update key** in the Keychain. It was made once with Sparkle's `generate_keys`, under the account `io.github.obadasemary.ehki`, Ehki's first name. Keep a copy somewhere safe outside this repository: without it, people who have Ehki can never be updated.

5. **iCloud**, only if the release should have it. Without these steps, release with `ICLOUD=none`, and Ehki shows no iCloud at all.

   In [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources), for your team:

   1. Identifiers → **+** → iCloud Containers: `iCloud.com.SamuraiStudios.Ehki`. A container can never be deleted or renamed.
   2. Identifiers → App IDs → `com.SamuraiStudios.Ehki`, explicit, for macOS. Make it if it is not there. Turn on **iCloud** with CloudKit and choose that container, and turn on **Push Notifications**.
   3. Profiles → **+** → Distribution → **Developer ID**, for the Mac: this App ID, and the same Developer ID Application certificate the release is signed with. Name it `Ehki Developer ID iCloud`, download it, and keep it outside this repository.

   Then give the container its one record type. In the [CloudKit Console](https://icloud.developer.apple.com), open the container in Development → **Import Schema…** and choose `Resources/CloudKit.ckdb`. It should say **Validation Passed**.

   Last, **Deploy Schema Changes…** to Production. It should list one new type, `Item`, and no indexes. Released copies use Production only, and a deployed type cannot be taken back.

## Try iCloud for real

The tests use a made-up iCloud. After changing anything in `Sources/EhkiSync`, also run this with the iCloud profile. It sends 300 made-up dictations to your own iCloud in zones of their own, brings them back on an empty copy, deletes one, and then deletes its zones. It takes about a minute and does not touch Ehki's zones.

```
tools/icloud-trial/run.sh <file>.provisionprofile
```

## Try it first

```
make engines
make test
make release TEAM=<team ID> VERSION=0.1.0 ICLOUD=none DRY_RUN=1
```

The dry run builds, signs, checks every program inside, makes the download, signs the update and writes its entry, all in `build/release-dry-run`. It does not send the app to Apple or publish anything. macOS may ask once to let Sparkle's tools use the update key. They must answer within a minute, or the script stops.

Add `TIMESTAMP=1` to also get Apple's date on each signature, as a real release does. That sends Apple a fingerprint of each signature, not the app.

## Release

1. Be on `main`, with everything committed and pushed. The script refuses anything else uncommitted.
2. Write what is new in `docs/releases/<version>.md` and `docs/releases/<version>.ar.md`, and commit them. The update window shows the Arabic one when Ehki is in Arabic. Run `make test`.
3. Build it and have Apple check it. This sends the app to Apple and waits, usually a few minutes:

   ```
   make release TEAM=<team ID> PROFILE=<profile> VERSION=0.1.0 ICLOUD=<file>.provisionprofile
   ```

   The script stops if the rights in the app and the profile do not match, or if the profile is for another team, certificate or app, or ends within a year. macOS would refuse to open such a copy. It checks the built app, and again the app inside the zip and inside the disk image, with `scripts/check-download.sh`.

   The build number is the number of commits, so it always grows.
4. Open `build/release/Ehki-0.1.0.dmg` on a Mac that never had Ehki. Drag Ehki to Applications and open it: it should ask for the language and the look. Dictate once. Opened straight from the disk image, it should move itself to Applications.

People download the `.dmg`. The `.zip` is what installed copies use to update themselves.

## Publish

Do these in order. People's copies read `appcast.xml` from `main`, so the download has to be there first.

1. Tag the commit that was built, and put the zip on GitHub with its notes:

   ```
   git tag v0.1.0
   git push origin v0.1.0
   gh release create v0.1.0 build/release/Ehki-0.1.0.dmg build/release/Ehki-0.1.0.zip --verify-tag --title "Ehki 0.1.0" --notes-file docs/releases/0.1.0.md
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
