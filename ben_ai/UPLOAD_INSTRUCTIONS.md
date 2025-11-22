No bypass file for GitHub web 100-file limit

Short answer
- There is no special "bypass" file you can add to a repo that tells GitHub's web uploader to accept more than 100 files. That limit is enforced by the web UI, not by repository metadata.

Recommended ways to upload the project (choose one)

1) Use Git (recommended)
- Initialize and push from PowerShell (replace URL with your repo):
```powershell
git init
git add .
git commit -m "Initial commit"
git remote add origin https://github.com/<your-username>/<your-repo>.git
git branch -M main
git push -u origin main
```

2) Use GitHub Desktop (GUI)
- Install GitHub Desktop, choose "Add a repository" → "Create new" or "Add an existing repository" and follow the GUI to commit and push. GitHub Desktop bypasses the web UI upload limit.

3) Upload a ZIP to GitHub Releases (works for single large upload)
- Create a `.zip` of the repository and upload it as a Release asset from the GitHub web UI. This doesn't create the repo tree but provides the code to download and install.

4) Use the web UI but in smaller batches
- If you must use the web "Upload files" button, upload in batches of <=100 files. Commit each batch.

Notes about this repo
- Current file count: small (11 files). You can upload with the web UI without hitting the 100-file limit.
- If you later add many generated files (e.g. `node_modules`, `platforms`) keep them out of the repo. The recommended flow is to keep the repo minimal and use GitHub Actions for builds.

If you'd like, I can:
- Walk you through pushing this repo from PowerShell step-by-step.
- Patch the CI to use your keystore (you'll provide secrets) so downloaded APK is signed with your key.
- Create a small release ZIP and upload instructions if you prefer that route.
