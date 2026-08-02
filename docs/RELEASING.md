# Releasing MacForge

Releases are cut from the command line. `Scripts/release.sh` runs every step in order and
refuses to proceed if the tree is dirty, the branch is not `main`, `HEAD` differs from
`origin/main`, or the tag already exists.

```sh
make release VERSION=0.2.0
```

That runs: preflight → checks → version bump → build → notarize → package → commit → tag
→ push → GitHub release. Use `Scripts/release.sh 0.2.0 --dry-run` to produce a signed,
notarized DMG without tagging or publishing anything.

## One-time setup

### 1. Apple Developer Program

Notarization requires a paid Apple Developer Program membership under **your personal
Apple ID**. Enrol at <https://developer.apple.com/programs/>.

Do not use a work team for this project.

### 2. Developer ID certificate

In Xcode: **Settings → Accounts → [your Apple ID] → Manage Certificates → + → Developer
ID Application**. Confirm it landed:

```sh
security find-identity -v -p codesigning | grep "Developer ID Application"
```

`Scripts/build.sh` fails early with a clear message if this certificate is missing.

### 3. Notarization credentials

Store a notarytool profile in your keychain once:

```sh
xcrun notarytool store-credentials macforge \
  --apple-id "you@example.com" \
  --team-id "YOURTEAMID" \
  --password "app-specific-password"   # from appleid.apple.com
```

Then export the profile name so the scripts find it:

```sh
export MACFORGE_NOTARY_PROFILE=macforge
```

Without it, `Scripts/notarize.sh` falls back to `$APPLE_ID`, `$APPLE_TEAM_ID`, and
`$APPLE_APP_PASSWORD`.

### 4. Sparkle update signing key

Updates are signed with an EdDSA key that is separate from the Apple certificate. Create
the pair once, on your own Mac:

```sh
curl -fsSLO https://github.com/sparkle-project/Sparkle/releases/download/2.9.5/Sparkle-2.9.5.tar.xz
tar -xJf Sparkle-2.9.5.tar.xz bin/generate_keys
./bin/generate_keys
```

It stores the private key in your login keychain and prints the public key. Then:

- put the **public** key in the repository variable `SPARKLE_PUBLIC_KEY`
  (Settings ▸ Secrets and variables ▸ Actions ▸ Variables), and
- put the **private** key in the repository secret `SPARKLE_PRIVATE_KEY`
  (`./bin/generate_keys -x -` prints it).

Keep the private key. Losing it means no existing installation can ever be updated
again — a new key does not verify against what is already out there, and every user
would have to download MacForge by hand.

Until both exist, releases still build and publish; they simply are not offered as
updates. `SUPublicEDKey` stays empty, and Sparkle refuses anything it cannot verify.

## Releasing from CI

`.github/workflows/release.yml` runs the same scripts on a `v*` tag push. It needs these
repository secrets:

| Secret | What it is |
|--------|------------|
| `MACOS_CERTIFICATE` | Developer ID Application certificate, exported as `.p12`, base64-encoded |
| `MACOS_CERTIFICATE_PASSWORD` | Password set when exporting the `.p12` |
| `KEYCHAIN_PASSWORD` | Any random string — used for the temporary CI keychain |
| `APPLE_ID` | Apple ID email |
| `APPLE_TEAM_ID` | 10-character team ID |
| `APPLE_APP_PASSWORD` | App-specific password from appleid.apple.com |
| `SPARKLE_PRIVATE_KEY` | EdDSA private key that signs updates (see step 4) |

And one repository *variable*, which is public by design:

| Variable | What it is |
|----------|------------|
| `SPARKLE_PUBLIC_KEY` | EdDSA public key, baked into the app as `SUPublicEDKey` |

Export and encode the certificate:

```sh
# Keychain Access -> My Certificates -> right-click the Developer ID Application
# certificate -> Export -> .p12
base64 -i Certificates.p12 | pbcopy
```

The workflow refuses to build if the tag does not match `MARKETING_VERSION` in
`project.yml`, so a mistyped tag fails before anything is signed.

## Environment variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `MACFORGE_SIGN_IDENTITY` | `Developer ID Application` | Signing identity |
| `MACFORGE_NOTARY_PROFILE` | unset | notarytool keychain profile |
| `MACFORGE_ALLOW_ADHOC` | `0` | Set to `1` for an unsigned local build. Cannot be notarized or distributed |
| `SPARKLE_PUBLIC_KEY` | empty | Baked in as `SUPublicEDKey`. Empty means the build accepts no updates |
| `SPARKLE_PRIVATE_KEY` | unset | Signs the appcast. Unset means `Scripts/appcast.sh` skips it |

## How an update reaches people

1. `Scripts/appcast.sh` signs the DMG and writes `dist/appcast.xml` during the release.
2. The release workflow attaches `appcast.xml` to the GitHub release.
3. The website workflow, which also runs on `release: published`, downloads that asset
   into `website/` so it is served at the `SUFeedURL` the app was built with.

The appcast lives on the website and the DMG lives on the release, which is why
`appcast.sh` writes absolute download URLs pointing back at the release assets.

## Local smoke build

To produce a DMG without any Apple credentials:

```sh
MACFORGE_ALLOW_ADHOC=1 Scripts/build.sh
MACFORGE_ALLOW_ADHOC=1 Scripts/package.sh
```

The result is for local testing only — Gatekeeper will reject it on other machines.

## Website

The site at `website/` deploys automatically. `.github/workflows/pages.yml` runs on
pushes to `main` that touch the site or `docs/FEATURES.md`, and again whenever a release
is published so the download link updates.

`website/features.json` is generated from `docs/FEATURES.md` by `Scripts/gen-site.sh` —
ticking a checkbox there is what moves a feature from "Planned" to "Available" on the
site. Never hand-edit `features.json`.
