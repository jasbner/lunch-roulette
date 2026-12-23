# lunch-roulette
Lunch Roulette Android app (download from Releases)

## Automatic upload to Google Drive

When `android/release.sh` publishes a GitHub release, `.github/workflows/drive-upload.yml`
downloads that release's APK and replaces one file in Google Drive with it. The APK is still
built and signed on the dev machine, so the signing key never goes to GitHub. The upload refuses
to run if `versionCode` isn't higher than the one already on Drive, because the phone won't
install it as an update. If an upload fails (say, before the secrets were set), run the workflow
by hand from the Actions tab to retry it with the latest release.

One-time setup:

1. **Service account.** In the [Google Cloud console](https://console.cloud.google.com/), create a
   project, enable the **Google Drive API**, and create a service account with *no* roles. Under
   its *Keys* tab, add a JSON key and download it. (An existing one from another app works too.)
2. **Drive file.** Upload the current `lunch-roulette.apk` to Drive yourself, then share **that
   file** with the service account's email as *Editor*. (Service accounts have no storage of their
   own, so they can only update a file you own, not create one.) The file ID is the part of its
   link between `/d/` and `/view`.
3. **Repository secrets** (Settings → Secrets and variables → Actions):

   | Secret | Value |
   | --- | --- |
   | `GDRIVE_SA_KEY` | the whole JSON key file |
   | `GDRIVE_FILE_ID` | the Drive file ID |
