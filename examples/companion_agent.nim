## Agent Companion consommateur du SDK NimAgentLibrary (hors-ligne)
## Construit un Agent avec les outils Companion/NeuroA ; pas d'appel LLM requis
## pour l'enregistrement et l'introspection du registre.

import std/[os, strutils]
import nimagent
import companion

proc main() =
  let sdkRev = block:
    let p = getCurrentDir() / "SOURCE_REVISION"
    if fileExists(p): readFile(p).strip()
    else: "unknown"

  echo "=== Companion Agent (SDK consumer) ==="
  echo "NimAgentLibrary pin: ", sdkRev

  let reg = newCompanionToolRegistry()
  echo "Outils enregistrés: ", reg.tools.len
  for name in reg.tools.keys:
    echo "  - ", name

  # Construction agent offline : consomme le SDK, n'exécute pas de tour LLM.
  let agent = newAgent(
    name = "Companion",
    tools = reg,
    offline = true,
    security = false,
    systemPrompt = "Tu es un compagnon d'analyse de communication et d'hypothèses."
  )
  echo "Agent: ", agent.name
  echo "Companion agent prêt (offline)."

when isMainModule:
  main()
