# Android release signing

Android only installs an update over an existing app if both APKs are signed
with the **same key**. Without a fixed key, every GitHub Actions run signs the
release APK with a new throwaway debug key, so each new release fails to update
the previous one ("App not installed") and the user has to uninstall first,
which deletes the on-device library.

The workflow signs with your own key when four repository secrets exist, and
falls back to the debug key (with a warning in the log) when they do not.

## One-time setup

1. Create a keystore and **keep a backup of it and its passwords**. If you lose
   it you can never publish an update that installs over existing copies.

   ```sh
   keytool -genkeypair -v -keystore readlight-release.jks \
     -alias readlight -keyalg RSA -keysize 2048 -validity 10000
   ```

2. Encode it as one line of base64:

   ```sh
   base64 -w0 readlight-release.jks      # macOS: base64 -i readlight-release.jks
   ```

3. In the GitHub repository open **Settings → Secrets and variables → Actions**
   and add these secrets:

   | Secret | Value |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | the base64 text from step 2 |
   | `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
   | `ANDROID_KEY_ALIAS` | `readlight` (the alias from step 1) |
   | `ANDROID_KEY_PASSWORD` | the key password |

   Avoid a backslash (`\`) in the passwords.

4. Never commit the `.jks` file or passwords. `.gitignore` already excludes
   `*.jks`, `*.keystore` and `android/key.properties`.

The first APK signed with the new key still cannot update an older debug-signed
install: uninstall once, then every later release updates normally.
