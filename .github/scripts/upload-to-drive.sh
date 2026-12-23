#!/usr/bin/env bash
# Replace the contents of one existing Google Drive file with a new APK.
#
# Usage: upload-to-drive.sh <apk> <versionCode> <versionName> <release tag>
# Env:   GDRIVE_SA_KEY   service account JSON key (the whole file's contents)
#        GDRIVE_FILE_ID  ID of the Drive file shared with the service account as Editor
#
# The service account can only see files shared with it, so the broad "drive" scope still
# only reaches that one file. (The narrower drive.file scope can't touch a file the
# account didn't create itself.) Needs only bash, curl, jq and openssl.
set -euo pipefail

apk=$1 version_code=$2 version_name=$3 tag=$4
: "${GDRIVE_SA_KEY:?}" "${GDRIVE_FILE_ID:?}"

b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# --- Access token: sign a JWT with the service account key, trade it for a token. ---
client_email=$(jq -r .client_email <<<"$GDRIVE_SA_KEY")
key_file=$(mktemp)
trap 'rm -f "$key_file"' EXIT
jq -r .private_key <<<"$GDRIVE_SA_KEY" >"$key_file"

now=$(date +%s)
header=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)
claims=$(jq -cn --arg iss "$client_email" --argjson iat "$now" '{
  iss: $iss,
  scope: "https://www.googleapis.com/auth/drive",
  aud: "https://oauth2.googleapis.com/token",
  iat: $iat,
  exp: ($iat + 600)
}' | b64url)
signature=$(printf '%s.%s' "$header" "$claims" | openssl dgst -sha256 -sign "$key_file" | b64url)

token=$(curl -sSf https://oauth2.googleapis.com/token \
  --data-urlencode grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer \
  --data-urlencode "assertion=$header.$claims.$signature" | jq -r .access_token)

api=https://www.googleapis.com/drive/v3/files/$GDRIVE_FILE_ID
upload=https://www.googleapis.com/upload/drive/v3/files/$GDRIVE_FILE_ID

# --- Refuse to replace a build with one the phone won't install over it. ---
previous=$(curl -sSf -H "Authorization: Bearer $token" \
  "$api?fields=description&supportsAllDrives=true" | jq -r '.description // ""')
previous_code=$(grep -oE 'versionCode=[0-9]+' <<<"$previous" | cut -d= -f2 || true)
if [[ -n $previous_code && $version_code -le $previous_code ]]; then
  echo "::error::versionCode $version_code is not higher than the $previous_code already on Drive. Bump versionCode in android/AndroidManifest.xml."
  exit 1
fi

# --- Resumable upload: start a session (with new metadata), then send the bytes. ---
description="versionCode=$version_code versionName=$version_name release=$tag"
session=$(curl -sSf -X PATCH -D - -o /dev/null \
  -H "Authorization: Bearer $token" \
  -H "Content-Type: application/json; charset=UTF-8" \
  -H "X-Upload-Content-Type: application/vnd.android.package-archive" \
  --data "$(jq -cn --arg d "$description" '{description: $d}')" \
  "$upload?uploadType=resumable&supportsAllDrives=true" |
  tr -d '\r' | awk 'tolower($1) == "location:" { print $2 }')

curl -sSf -X PUT \
  -H "Content-Type: application/vnd.android.package-archive" \
  --data-binary "@$apk" \
  "$session" | jq -r '"Uploaded \(.name) (\(.id))"'
echo "Drive file now holds $description"
