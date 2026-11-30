## Pipeline Companion (entrée → hypothèses → options/brouillon)
## ===========================================================
## Enchaînement hors-ligne pour fixtures et agent consommateur.

import std/[json, os]
import neuroa
import nt_certainty
import hypothesis_store

type
  PipelineResult* = object
    entryText*: string
    userIntent*: string
    analysis*: CertaintyAnalysis
    storePath*: string
    options*: JsonNode
    drafts*: JsonNode
    display*: string

proc runEntryPipeline*(
  entryText: string;
  userIntent: string = "";
  storePath: string = "";
  skillsDir: string = "";
  retainDominantHypothesis: bool = true
): PipelineResult =
  ## Fixture / parcours : texte reçu → hypothèses (+ statut) → options + brouillons.
  let cfg = if skillsDir.len > 0: defaultNeuroAConfig(skillsDir) else: defaultNeuroAConfig()
  let session = newNeuroASession(cfg)

  result.entryText = entryText
  result.userIntent = userIntent
  result.analysis = session.evaluateHypotheses(entryText)

  if retainDominantHypothesis:
    result.analysis.retainDominant()

  let path = if storePath.len > 0: storePath
             else: getTempDir() / "companion_hypothesis_store.json"
  result.storePath = path
  discard saveAnalysis(path, result.analysis)

  # Relecture immédiate : le statut doit survivre au stockage
  let reloaded = loadAnalysis(path)
  result.analysis = reloaded.analysis
  result.display = reloaded.display

  let full = session.fullPipeline(entryText, userIntent = userIntent)
  result.options = full{"options"}
  result.drafts = full{"drafts"}
  if result.options.isNil: result.options = newJObject()
  if result.drafts.isNil: result.drafts = newJObject()

proc toJson*(r: PipelineResult): JsonNode =
  %*{
    "entry_text": r.entryText,
    "user_intent": r.userIntent,
    "store_path": r.storePath,
    "hypotheses": r.analysis.toJson(),
    "display": r.display,
    "options": r.options,
    "drafts": r.drafts
  }
