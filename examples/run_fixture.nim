## Fixture DEM-7 : entrée fictive → hypothèses (statut) → options/brouillon

import std/[os, json, strutils]
import companion

proc main() =
  let fixturePath = getCurrentDir() / "fixtures" / "fictional_entry.json"
  let fixture = parseFile(fixturePath)
  let text = fixture{"received_text"}.getStr("")
  let intent = fixture{"user_intent"}.getStr("")
  let storePath = getTempDir() / "companion_fixture_hypotheses.json"

  echo "=== Fixture Companion DEM-7 ==="
  echo "Entrée : ", text[0 .. min(60, text.high)], "..."

  let pipe = runEntryPipeline(text, intent, storePath)
  echo "\n--- Affichage hypothèses (statuts) ---"
  echo pipe.display

  # Confirmer une hypothèse retenue et vérifier conservation après relecture
  var bundle = loadAnalysis(storePath)
  var confirmedId = ""
  for h in bundle.analysis.hypotheses:
    if h.status == hsRetained:
      confirmedId = h.frameId
      break
  if confirmedId.len == 0 and bundle.analysis.hypotheses.len > 0:
    confirmedId = bundle.analysis.hypotheses[0].frameId

  doAssert confirmedId.len > 0, "Aucune hypothèse à confirmer"
  doAssert bundle.analysis.setHypothesisStatus(confirmedId, hsConfirmed)
  updateAndSave(storePath, bundle)

  let again = loadAnalysis(storePath)
  var found = false
  for h in again.analysis.hypotheses:
    if h.frameId == confirmedId:
      doAssert h.status == hsConfirmed, "Statut non conservé au stockage"
      found = true
      echo "\nStatut conservé pour ", confirmedId, " : ", h.status
  doAssert found

  echo "\n--- Options ---"
  echo pretty(pipe.options)
  echo "\n--- Brouillons ---"
  echo pretty(pipe.drafts)
  echo "\nStore : ", storePath
  echo "FIXTURE_OK"

when isMainModule:
  main()
