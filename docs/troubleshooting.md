# Troubleshooting

- **gh: not logged in** → `gh auth login`, then `gh auth setup-git`.
- **push rejected / auth failed** → `gh auth setup-git`, or use a token with `repo` and `workflow` scopes.
- **Downloads folder not found** → run `termux-setup-storage` and allow access.
- **Build fails on formatting warning** → formatting is informational; run the *Auto Format* workflow.
- **`flutter create` / icon step fails** → open the failing step's log with `monitor-share-fountain.sh --logs`.
- **APK won't install** → enable "install unknown apps" for your file manager; uninstall a differently signed older build first.
- **macOS says the app is damaged/unverified** → the build is unsigned; right-click → Open.
