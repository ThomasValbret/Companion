<img src="https://raw.githubusercontent.com/ThomasValbret/ThomasValbret/4230ac3aebfb220a2c186a7b709fa870a9024b19/images/Companion.webp" width="100%" alt="Deux oiseaux en papier reliés par un fil">

# Companion

[Prérequis](#prérequis) · [Contenu](#contenu) · [Invariant](#invariant-dem-7)

Agent consommateur du SDK [NimAgentLibrary](https://github.com/ThomasValbret/NimAgentLibrary) :
analyse de communication, hypothèses NeuroA, options et brouillons.

Récupéré depuis `nimagent_origine` `master@1140710be042e09827f711d7b977a1fa6a7273d9`
(`nimagent_lib/src/companion/**`, outils, exemples, tests). Les heuristiques
personnelles (intention FR, porte mémoire) restent dans ce dépôt.

## Prérequis

- Nim >= 2.4.0
- SDK épinglé : voir `SOURCE_REVISION` (`5ac86c1…`)

```bash
# Installer le SDK depuis le checkout local (chemin ou clone détaché au SHA)
nimble --nimbleDir:./nimble-local -y install --path:../NimAgentLibrary
export NIMBLE_DIR="$PWD/nimble-local"
nimble test
nimble fixture
```

## Contenu

| Chemin | Rôle |
| --- | --- |
| `src/companion/` | Modules domaine + skills JSON/YAML versionnés |
| `src/companion/tools/` | Outils enregistrés sur le `ToolRegistry` SDK |
| `src/companion/personal/` | Règles d'intention et heuristiques mémoire |
| `fixtures/fictional_entry.json` | Entrée fictive DEM-7 |
| `examples/` | Démo, NeuroA, agent offline, fixture |

## Invariant DEM-7

Le pipeline `entrée → hypothèses → options/brouillon` persiste chaque hypothèse
avec un champ `status` (`candidate` / `retained` / `discarded` / `confirmed`)
conservé à l'affichage (`toTable`) et au stockage JSON (`hypothesis_store`).
