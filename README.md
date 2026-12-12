# JellyRemote

Télécommande pour la lecture Jellyfin : une extension Chrome et une app iOS (thème sombre).

Pas de serveur intermédiaire : les deux clients passent par l'API de contrôle à distance
de ton serveur Jellyfin (`/Sessions`), qui relaie les commandes à l'onglet Jellyfin ouvert sur le PC.

```
extension/   Extension Chrome (MV3, sans build)
ios/         App iOS SwiftUI (projet généré par XcodeGen)
```

## Extension

- Dev : `chrome://extensions` → mode développeur → « Charger l'extension non empaquetée » → `extension/`.
- Popup : lecture/pause, ±10/30 s, précédent/suivant, seek, volume, choix de l'appareil.
- Raccourcis globaux : `Alt+Shift+P` (lecture/pause), autres dans `chrome://extensions/shortcuts`.

## iOS

```bash
cd ios && xcodegen generate && open JellyRemote.xcodeproj
```

## Releases

| Tag | Résultat |
| --- | --- |
| `extension-v1.2.3` | Release GitHub avec `jellyremote-extension-1.2.3.zip` |
| `ios-v1.2.3` | Release GitHub avec `JellyRemote-1.2.3.ipa` (non signée, à installer via AltStore / Sideloadly) |
