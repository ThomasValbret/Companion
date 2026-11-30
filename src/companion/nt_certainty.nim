## NT Certainty Model
## ==================
## Évaluation structurée d'hypothèses avec soutien factuel,
## contradictions, et verdict structurel.

import std/[json, strutils, tables, sequtils, os]

# ─── Types ───

type
  HypothesisStatus* = enum
    hsCandidate = "candidate"   ## Produite par l'évaluation, non tranchée
    hsRetained = "retained"     ## Conservée pour la suite du pipeline
    hsDiscarded = "discarded"   ## Écartée explicitement
    hsConfirmed = "confirmed"   ## Validée par l'utilisateur / le stockage

  HypothesisFrame* = object
    id*: string
    label*: string
    description*: string
    supportCues*: seq[string]
    contradictionCues*: seq[string]
    verdict*: string
    color*: string

  HypothesisResult* = object
    frameId*: string
    frameLabel*: string
    supportScore*: float          ## 0.0–1.0
    contradictionScore*: float     ## 0.0–1.0
    verdict*: string
    confidence*: float             ## 0.0–1.0
    status*: HypothesisStatus      ## Conservé à l'affichage et au stockage

  NTCertaintyModel* = ref object
    frames*: seq[HypothesisFrame]
    loaded*: bool

  CertaintyAnalysis* = object
    sourceText*: string
    hypotheses*: seq[HypothesisResult]
    dominantVerdict*: string
    overallConfidence*: float

# ─── Chargement ───

proc loadHypothesisFrames*(model: NTCertaintyModel; path: string = "") =
  let skillPath = if path.len > 0: path
                  else: currentSourcePath.parentDir / "skills" / "hypothesis_frames.json"
  if not fileExists(skillPath):
    model.loaded = false
    return

  try:
    let data = parseFile(skillPath)
    if data.hasKey("frames") and data{"frames"}.kind == JArray:
      for f in data{"frames"}:
        var cues: seq[string] = @[]
        if f.hasKey("support_cues") and f{"support_cues"}.kind == JArray:
          for c in f{"support_cues"}: cues.add(c.getStr(""))

        var contradictions: seq[string] = @[]
        if f.hasKey("contradiction_cues") and f{"contradiction_cues"}.kind == JArray:
          for c in f{"contradiction_cues"}: contradictions.add(c.getStr(""))

        model.frames.add(HypothesisFrame(
          id: f{"id"}.getStr(""),
          label: f{"label"}.getStr(""),
          description: f{"description"}.getStr(""),
          supportCues: cues,
          contradictionCues: contradictions,
          verdict: f{"verdict"}.getStr(""),
          color: f{"color"}.getStr("amber")
        ))
    model.loaded = true
  except:
    model.loaded = false

proc newNTCertaintyModel*(skillPath: string = ""): NTCertaintyModel =
  result = NTCertaintyModel(frames: @[], loaded: false)
  result.loadHypothesisFrames(skillPath)

# ─── Évaluation ───

proc evaluate*(model: NTCertaintyModel; text: string): CertaintyAnalysis =
  ## Évalue chaque hypothèse contre le texte.
  result.sourceText = text
  let t = text.toLowerAscii()

  for f in model.frames:
    var supportCount = 0
    var contradictionCount = 0

    for cue in f.supportCues:
      if t.find(cue.toLowerAscii()) >= 0:
        supportCount += 1

    for cue in f.contradictionCues:
      if t.find(cue.toLowerAscii()) >= 0:
        contradictionCount += 1

    let supportScore = if f.supportCues.len > 0: float(supportCount) / float(f.supportCues.len) else: 0.0
    let contradictionScore = if f.contradictionCues.len > 0: float(contradictionCount) / float(f.contradictionCues.len) else: 0.0

    # Confiance = support ajusté par contradictions
    var confidence = supportScore
    if contradictionScore > 0.3:
      confidence *= (1.0 - contradictionScore * 0.5)

    result.hypotheses.add(HypothesisResult(
      frameId: f.id,
      frameLabel: f.label,
      supportScore: supportScore,
      contradictionScore: contradictionScore,
      verdict: f.verdict,
      confidence: confidence,
      status: hsCandidate
    ))

  # Déterminer le verdict dominant
  var bestIdx = -1
  var bestConf = -1.0
  for i, h in result.hypotheses:
    if h.confidence > bestConf:
      bestConf = h.confidence
      bestIdx = i

  if bestIdx >= 0:
    result.dominantVerdict = result.hypotheses[bestIdx].verdict
    result.overallConfidence = bestConf
  else:
    result.dominantVerdict = "Aucune hypothèse dominante"
    result.overallConfidence = 0.0

# ─── Formattage ───

proc parseHypothesisStatus*(s: string): HypothesisStatus =
  case s.toLowerAscii()
  of "retained": hsRetained
  of "discarded": hsDiscarded
  of "confirmed": hsConfirmed
  else: hsCandidate

proc setHypothesisStatus*(analysis: var CertaintyAnalysis; frameId: string; status: HypothesisStatus): bool =
  ## Met à jour le statut d'une hypothèse ; false si l'id est inconnu.
  for h in analysis.hypotheses.mitems:
    if h.frameId == frameId:
      h.status = status
      return true
  false

proc retainDominant*(analysis: var CertaintyAnalysis) =
  ## Marque l'hypothèse dominante `retained`, les autres `discarded` (si encore candidates).
  var bestIdx = -1
  var bestConf = -1.0
  for i, h in analysis.hypotheses:
    if h.confidence > bestConf:
      bestConf = h.confidence
      bestIdx = i
  for i in 0 ..< analysis.hypotheses.len:
    if i == bestIdx:
      if analysis.hypotheses[i].status == hsCandidate:
        analysis.hypotheses[i].status = hsRetained
    elif analysis.hypotheses[i].status == hsCandidate:
      analysis.hypotheses[i].status = hsDiscarded

proc toTable*(analysis: CertaintyAnalysis): string =
  result = "## Évaluation des hypothèses\n\n"
  result &= "| Hypothèse | Soutien | Contradictions | Verdict | Confiance | Statut |\n"
  result &= "|-----------|---------|----------------|---------|-----------|--------|\n"
  for h in analysis.hypotheses:
    let sup = $(int(h.supportScore * 100)) & "%"
    let cont = $(int(h.contradictionScore * 100)) & "%"
    let conf = $(int(h.confidence * 100)) & "%"
    result &= "| " & h.frameLabel & " | " & sup & " | " & cont & " | " & h.verdict & " | " & conf & " | " & $h.status & " |\n"
  result &= "\n**Verdict dominant** : " & analysis.dominantVerdict & "\n"
  result &= "**Confiance globale** : " & $(int(analysis.overallConfidence * 100)) & "%\n"

proc toJson*(analysis: CertaintyAnalysis): JsonNode =
  var hypArr = newJArray()
  for h in analysis.hypotheses:
    hypArr.add(%*{
      "frame_id": h.frameId,
      "label": h.frameLabel,
      "support_score": h.supportScore,
      "contradiction_score": h.contradictionScore,
      "verdict": h.verdict,
      "confidence": h.confidence,
      "status": $h.status
    })
  %*{
    "source_text": analysis.sourceText,
    "hypotheses": hypArr,
    "dominant_verdict": analysis.dominantVerdict,
    "overall_confidence": analysis.overallConfidence
  }

proc fromJson*(node: JsonNode): CertaintyAnalysis =
  ## Recharge une analyse ; le statut de chaque hypothèse est préservé.
  result.sourceText = node{"source_text"}.getStr("")
  result.dominantVerdict = node{"dominant_verdict"}.getStr("")
  result.overallConfidence = node{"overall_confidence"}.getFloat(0.0)
  result.hypotheses = @[]
  if node.hasKey("hypotheses") and node{"hypotheses"}.kind == JArray:
    for h in node{"hypotheses"}:
      result.hypotheses.add(HypothesisResult(
        frameId: h{"frame_id"}.getStr(""),
        frameLabel: h{"label"}.getStr(""),
        supportScore: h{"support_score"}.getFloat(0.0),
        contradictionScore: h{"contradiction_score"}.getFloat(0.0),
        verdict: h{"verdict"}.getStr(""),
        confidence: h{"confidence"}.getFloat(0.0),
        status: parseHypothesisStatus(h{"status"}.getStr("candidate"))
      ))

# ─── Tests rapides ───

when isMainModule:
  let model = newNTCertaintyModel()
  let sample = """Cher collègue,
Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
Bien à vous."""

  let analysis = model.evaluate(sample)
  echo toTable(analysis)
