# Provenance — lot Companion (DEM-7)

| Élément | Valeur |
| --- | --- |
| Source | `ThomasValbret/nimagent_origine` `master@1140710be042e09827f711d7b977a1fa6a7273d9` |
| Racine | `nimagent_lib/` |
| Cible | `ThomasValbret/Companion` (dépôt auparavant squelette : README seul) |
| SDK consommé | `NimAgentLibrary` `5ac86c1a215ccf2a3c3332ca6873d15dc2f903e5` (`SOURCE_REVISION`) |

## Chemins portés

- `src/companion/**` (10 modules Nim + skills JSON/YAML)
- Outils adaptés SDK : `src/companion/tools/{companion_tool,neuroa_tool}.nim`
- Exemples : `examples/{companion_demo,neuroa_standalone,companion_agent,run_fixture}.nim`
- Tests : `tests/test_{companion,pipeline,personal}.nim`
- Intent FR : `src/companion/personal/intent_rules.nim` (depuis `assistant/intent_priority.nim`)
- Heuristiques mémoire : `src/companion/personal/memory_heuristics.nim` (depuis `memory/memory_write_gate.nim`)

## Adaptations (non copie aveugle)

- `draft_assistant` importe `nimagent/messages` (plus `../messages` monolithe).
- Outils retournent `Future[string]` / schémas JSON objet (API `Tool` SDK 0.3).
- Ajout `HypothesisStatus` + `hypothesis_store` (statut conservé affichage/stockage).
- Pipeline `runEntryPipeline` pour la fixture DEM-7.

## Non dupliqué

Aucune brique SDK (registry, messages, agent) n'est re-implémentée : dépendance `nimagent` uniquement.
