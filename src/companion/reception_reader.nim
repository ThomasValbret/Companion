## Reception Reader
## =================
## Lecteur de réception : analyse phrase par phrase de ta propre réponse
## pour voir ce que chaque phrase fait institutionnellement.

import std/[json, strutils, tables, sequtils, os]

# ─── Types ───

type
  ReceptionFrame* = object
    id*: string
    label*: string
    description*: string
    example*: string
    institutionalEffect*: string
    protects*: string
    risks*: string

  PhraseAnalysis* = object
    phrase*: string
    frameId*: string
    frameLabel*: string
    institutionalEffect*: string
    protects*: string
    risks*: string

  ReceptionReadResult* = object
    sourceText*: string
    phrases*: seq[PhraseAnalysis]
    summary*: string

  ReceptionReader* = ref object
    frames*: seq[ReceptionFrame]
    loaded*: bool

# ─── Chargement ───

proc loadReceptionFrames*(reader: ReceptionReader; path: string = "") =
  let skillPath = if path.len > 0: path
                  else: currentSourcePath.parentDir / "skills" / "reception_frames.json"
  if not fileExists(skillPath):
    reader.loaded = false
    return

  try:
    let data = parseFile(skillPath)
    if data.hasKey("frames") and data{"frames"}.kind == JArray:
      for f in data{"frames"}:
        reader.frames.add(ReceptionFrame(
          id: f{"id"}.getStr(""),
          label: f{"label"}.getStr(""),
          description: f{"description"}.getStr(""),
          example: f{"example"}.getStr(""),
          institutionalEffect: f{"institutional_effect"}.getStr(""),
          protects: f{"protects"}.getStr(""),
          risks: f{"risks"}.getStr("")
        ))
    reader.loaded = true
  except:
    reader.loaded = false

proc newReceptionReader*(skillPath: string = ""): ReceptionReader =
  result = ReceptionReader(frames: @[], loaded: false)
  result.loadReceptionFrames(skillPath)

# ─── Analyse ───

proc analyze*(reader: ReceptionReader; text: string): ReceptionReadResult =
  ## Analyse phrase par phrase du texte de l'utilisateur.
  result.sourceText = text

  # Découpage simple en phrases
  var phrases: seq[string] = @[]
  var current = ""
  for c in text:
    current.add(c)
    if c == '.' or c == '!' or c == '?' or c == '\n':
      let trimmed = current.strip()
      if trimmed.len > 0:
        phrases.add(trimmed)
      current = ""
  if current.strip().len > 0:
    phrases.add(current.strip())

  for phrase in phrases:
    var bestFrame: ReceptionFrame
    var bestScore = 0
    let pLower = phrase.toLowerAscii()

    for f in reader.frames:
      var score = 0
      # Heuristique : mots-clés de l'exemple ou du label
      let keywords = f.example.toLowerAscii().splitWhitespace() &
                     f.label.toLowerAscii().splitWhitespace()
      for kw in keywords:
        if kw.len > 3 and pLower.find(kw) >= 0:
          score += 1

      if score > bestScore:
        bestScore = score
        bestFrame = f

    if bestScore > 0:
      result.phrases.add(PhraseAnalysis(
        phrase: phrase,
        frameId: bestFrame.id,
        frameLabel: bestFrame.label,
        institutionalEffect: bestFrame.institutionalEffect,
        protects: bestFrame.protects,
        risks: bestFrame.risks
      ))
    else:
      result.phrases.add(PhraseAnalysis(
        phrase: phrase,
        frameId: "none",
        frameLabel: "Aucun frame détecté",
        institutionalEffect: "Phrase neutre ou non catégorisée",
        protects: "N/A",
        risks: "N/A"
      ))

  if result.phrases.len > 0:
    result.summary = "Analyse de " & $result.phrases.len & " phrase(s)."
  else:
    result.summary = "Aucune phrase détectée."

# ─── Formattage ───

proc toTable*(readResult: ReceptionReadResult): string =
  var res = "## Lecteur de Réception\n\n"
  for p in readResult.phrases:
    res &= "**Phrase** : \"" & p.phrase & "\"\n\n"
    res &= "| Frame | Ce que cela fait | Ce que cela protège | Ce que cela risque |\n"
    res &= "|-------|------------------|---------------------|---------------------|\n"
    res &= "| " & p.frameLabel & " | " & p.institutionalEffect & " | " & p.protects & " | " & p.risks & " |\n\n"
  res &= "**Résumé** : " & readResult.summary & "\n"
  return res

proc toJson*(readResult: ReceptionReadResult): JsonNode =
  var arr = newJArray()
  for p in readResult.phrases:
    arr.add(%*{
      "phrase": %p.phrase,
      "frame_id": %p.frameId,
      "frame_label": %p.frameLabel,
      "institutional_effect": %p.institutionalEffect,
      "protects": %p.protects,
      "risks": %p.risks
    })
  var res = newJObject()
  res["source_text"] = %readResult.sourceText
  res["phrases"] = arr
  res["summary"] = %readResult.summary
  res["count"] = %readResult.phrases.len
  return res

# ─── Tests rapides ───

when isMainModule:
  let reader = newReceptionReader()
  let sample = "J'étais en train de vous écrire. Cette décision tombe à juste propos. J'ai pleine conscience de la prudence nécessaire et je vous remercie de l'accepter."
  let res = reader.analyze(sample)
  echo toTable(res)
