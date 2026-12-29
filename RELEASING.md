<!--
SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Releasing RbBioLab AI

A release is built by GitHub Actions, not on anyone's laptop:
[`.github/workflows/release.yml`](.github/workflows/release.yml) builds the
Linux AppImage and the Windows x86_64 (MSVC) installer, checks that the Linux
build is reproducible by building it twice and comparing the digests, signs
both where the keys are configured, and publishes a **draft** release with the
artefacts and their `.sha256` files attached.

The draft is deliberate: the workflow never publishes a release on its own, and
it never signs with a key that is not there. A build without the signing
secrets still produces artefacts, and says in the job summary and in the
release notes, in plain words, that they are unsigned.

## Cutting a release

1. Bump `VERSION` in `lib/rbbiolab/version.rb` and write the version's section
   in `CHANGELOG.md`. Merge that to `main`.
2. Tag the merge commit and push the tag:

   ```sh
   git tag -s v1.0.1 -m "RbBioLab AI 1.0.1"
   git push origin v1.0.1
   ```

   The workflow refuses a tag that disagrees with `lib/rbbiolab/version.rb`,
   because a release whose tag and version differ is a release nobody can
   reason about afterwards.
3. Watch the run in the Actions tab. The job summary of each build job says
   whether its artefact is signed.
4. Open the draft release, read the notes, and publish it yourself.

To build and check without publishing anything, run the workflow by hand from
the Actions tab and leave "publish" unticked.

## What you have to set up yourself

None of this can be done from a thread or a container — it is all in your
repository's settings, and the keys are yours.

### Secrets (Settings → Secrets and variables → Actions → New repository secret)

| Secret | What it is | Without it |
| --- | --- | --- |
| `RELEASE_GPG_PRIVATE_KEY` | The armoured private key: `gpg --armor --export-secret-keys <key-id>`, pasted whole, including the `BEGIN`/`END` lines | The AppImage is built and unsigned |
| `RELEASE_GPG_PASSPHRASE` | That key's passphrase. Leave it out only if the key has none | Signing fails: the runner has no terminal to type a passphrase into |
| `RELEASE_GPG_KEY_ID` | The key id or fingerprint to sign with, e.g. `15CB886707ADE9335F4D0C5B61E0FC0AB557F8DE` | The AppImage is built and unsigned |
| `WINDOWS_SIGNING_PFX_BASE64` | The code-signing certificate as base64: `base64 -w0 cert.pfx` | The Windows launcher is built and unsigned, and SmartScreen warns whoever downloads it |
| `WINDOWS_SIGNING_PASSWORD` | That `.pfx` file's password | `signtool` cannot open the certificate and the build fails |

Use a signing subkey rather than your primary key, and publish the public key
somewhere a user can find it — a signature is only worth what the reader can
check it against.

### Settings

* **Actions → General → Workflow permissions**: the `publish` job asks for
  `contents: write` itself, so the default read-only setting is enough. If your
  organisation disables `GITHUB_TOKEN` write access entirely, the job cannot
  create the draft; the artefacts are still on the run.
* **Actions → General → Allow actions**: the workflow uses
  `actions/checkout`, `actions/upload-artifact`, `actions/download-artifact`,
  `ruby/setup-ruby`, `dtolnay/rust-toolchain` and
  `softprops/action-gh-release`. Where only selected actions are allowed, those
  six have to be on the list.
* **Tag protection**, if you want only yourself to be able to start a release.
* Nothing in the release workflow needs a self-hosted runner: it uses
  `ubuntu-latest` and `windows-latest`.

## What travels inside the packages

Neither package expects anything on the machine it runs on. Both carry the Ruby
interpreter, its standard library, the GUI gems, the native library and the
GTK4 libraries those load; the Windows one carries a portable RubyInstaller
build pinned by SHA-256, so a release cannot change because an upstream file
did. `packaging/smoke.sh` runs the staged tree through a `PATH` with no
interpreter on it, in CI on every pull request and in the release run before
anything is published.

The graphics stack is deliberately left out: glibc, Mesa, libGL, the Vulkan
ICDs, X11 and Wayland have to be the host's own, or the window never appears on
a machine whose driver is newer than the build container's.

## What the workflow does not claim

* **The Windows installer has not been installed by anyone here.** It is built
  and signed on a Windows runner, and the GUI gems are compiled there against
  MSYS2, but nobody on this side has run the installer on a Windows desktop.
  The release notes say so rather than implying otherwise.
* **Reproducibility is checked on Linux only.** The Windows script writes the
  same kind of manifest, but no job compares two Windows builds yet.
* **A signature says who built it, not that it is correct.** Signing is here so
  a download can be traced to this repository and this key, and nothing more.
