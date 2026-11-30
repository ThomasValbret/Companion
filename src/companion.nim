## Companion — agent consommateur du SDK NimAgentLibrary
## =====================================================
## Domaine applicatif récupéré depuis nimagent_origine `src/companion/**`.
## Le SDK (`nimagent`) est une dépendance ; il n'est pas dupliqué ici.

import companion/[
  skill_parser,
  communication_analyzer,
  draft_assistant,
  journal_manager,
  companion,
  literal_decoder,
  nt_certainty,
  reception_reader,
  option_synthesizer,
  neuroa,
  hypothesis_store,
  pipeline
]
import companion/personal/[intent_rules, memory_heuristics]
import companion/tools/[companion_tool, neuroa_tool]

export skill_parser
export communication_analyzer
export draft_assistant
export journal_manager
export companion
export literal_decoder
export nt_certainty
export reception_reader
export option_synthesizer
export neuroa
export hypothesis_store
export pipeline
export intent_rules
export memory_heuristics
export companion_tool
export neuroa_tool

import nimagent/tools/registry

proc registerAllCompanionTools*(reg: ToolRegistry) =
  ## Enregistre outils Companion + NeuroA sur un registre SDK.
  registerCompanionTools(reg)
  registerNeuroaTools(reg)

proc newCompanionToolRegistry*(): ToolRegistry =
  result = newToolRegistry()
  registerAllCompanionTools(result)
