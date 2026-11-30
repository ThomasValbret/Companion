## test_pipeline.nim — entrée → hypothèses → options/brouillon + statut

import std/[os, json, strutils, unittest]
import companion/[nt_certainty, hypothesis_store, pipeline, neuroa]

suite "Hypothesis status persistence":

  test "evaluate marque candidate puis retainDominant":
    let session = newNeuroASession()
    let text = "Cher collègue, compte tenu des recommandations du service, je souhaite que vous ayez un seul dossier."
    var analysis = session.evaluateHypotheses(text)
    check analysis.hypotheses.len >= 1
    for h in analysis.hypotheses:
      check h.status == hsCandidate
    analysis.retainDominant()
    var retained = 0
    for h in analysis.hypotheses:
      if h.status == hsRetained: inc retained
    check retained == 1

  test "save/load conserve le statut":
    let session = newNeuroASession()
    var analysis = session.evaluateHypotheses(
      "Message formel avec consignes graduelles et point en fin de semaine."
    )
    analysis.retainDominant()
    let path = getTempDir() / "companion_test_hyp_store.json"
    discard saveAnalysis(path, analysis, id = "test-bundle")
    let loaded = loadAnalysis(path)
    check loaded.id == "test-bundle"
    check loaded.analysis.hypotheses.len == analysis.hypotheses.len
    for i, h in loaded.analysis.hypotheses:
      check h.status == analysis.hypotheses[i].status
      check h.frameId == analysis.hypotheses[i].frameId
      check h.verdict == analysis.hypotheses[i].verdict

  test "confirmed survit à updateAndSave et relecture":
    let session = newNeuroASession()
    var analysis = session.evaluateHypotheses("Ton formel institutionnel, mesures graduelles.")
    let path = getTempDir() / "companion_test_hyp_confirm.json"
    var bundle = saveAnalysis(path, analysis)
    let frameId = bundle.analysis.hypotheses[0].frameId
    check bundle.analysis.setHypothesisStatus(frameId, hsConfirmed)
    updateAndSave(path, bundle)
    let again = loadAnalysis(path)
    check again.analysis.hypotheses[0].status == hsConfirmed
    check again.display.contains("confirmed")

suite "Entry pipeline fixture":

  test "runEntryPipeline produit hypothèses, options, drafts":
    let fixture = parseFile(getCurrentDir() / "fixtures" / "fictional_entry.json")
    let text = fixture{"received_text"}.getStr("")
    let intent = fixture{"user_intent"}.getStr("")
    let path = getTempDir() / "companion_pipeline_fixture.json"
    let pipe = runEntryPipeline(text, intent, path)
    check pipe.analysis.hypotheses.len >= 1
    check fileExists(path)
    let stored = parseFile(path)
    check stored{"analysis"}{"hypotheses"}.kind == JArray
    for h in stored{"analysis"}{"hypotheses"}:
      check h.hasKey("status")
    check pipe.drafts.kind == JObject or pipe.drafts.kind == JNull
    # drafts may be object with drafts array
    if pipe.drafts.hasKey("drafts"):
      check pipe.drafts{"drafts"}.kind == JArray
