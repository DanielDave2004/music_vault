# Music Vault download page

Copy this download_page directory into the Music Vault repository. It uses plain HTML, CSS and JavaScript with local assets. No package installation is required.

1. Extract Music Vault.apk from the GitHub Actions artifact and put it at `download_page/downloads/Music Vault.apk`. Use the APK itself, not the artifact ZIP.
2. From download_page run `python -m http.server 8000` and visit http://localhost:8000. Opening index.html directly disables the download check.
3. For Vercel set the root directory to download_page, select Other and leave build and output overrides disabled. Ensure the APK is included in the deployment. If Git ignores it, check with `git check-ignore -v "download_page/downloads/Music Vault.apk"` from the repository root.
4. Verify the downloaded filename and the signed build before sharing the link.

The button checks for a nonempty, non-HTML response with HEAD. It does not verify signatures. Keep vercel.json with the site for APK response headers.

The two SVGs in assets are illustrative previews using sample music. To use real screenshots, update both the image src and enclosing link href for each preview in index.html. Use the same portrait ratio for both.
