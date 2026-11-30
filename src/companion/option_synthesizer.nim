## Option Synthesizer
## =================
## Synthétise un menu d'options avec évaluation risque/bénéfice.

import std/[json, strutils, tables, sequtils, os, algorithm]

# ─── Types ───

type
  OptionTemplate* = object
    id*: string
    label*: string
    action*: string
    riskLevel*: int              ## 0–3
    riskDescription*: string
    benefit*: string
    whenToUse*: string

  SynthesizedOption* = object
    id*: string
    label*: string
    action*: string
    riskLevel*: int
    riskDescription*: string
    benefit*: string
    whenToUse*: string
    relevanceScore*: float        ## 0.0–1.0

  OptionSynthesis* = object
    context*: string
    options*: seq[SynthesizedOption]
    recommendedIds*: seq[string]
    summary*: string

  OptionSynthesizer* = ref object
    templates*: seq[OptionTemplate]
    loaded*: bool

# ─── Chargement ───

proc loadOptionTemplates*(synth: OptionSynthesizer; path: string = "") =
  let skillPath = if path.len > 0: path
                  else: currentSourcePath.parentDir / "skills" / "option_templates.json"
  if not fileExists(skillPath):
    synth.loaded = false
    return

  try:
    let data = parseFile(skillPath)
    if data.hasKey("options") and data{"options"}.kind == JArray:
      for o in data{"options"}:
        synth.templates.add(OptionTemplate(
          id: o{"id"}.getStr(""),
          label: o{"label"}.getStr(""),
          action: o{"action"}.getStr(""),
          riskLevel: o{"risk_level"}.getInt(1),
          riskDescription: o{"risk_description"}.getStr(""),
          benefit: o{"benefit"}.getStr(""),
          whenToUse: o{"when_to_use"}.getStr("")
        ))
    synth.loaded = true
  except:
    synth.loaded = false

proc newOptionSynthesizer*(skillPath: string = ""): OptionSynthesizer =
  result = OptionSynthesizer(templates: @[], loaded: false)
  result.loadOptionTemplates(skillPath)

# ─── Synthèse ───

proc synthesize*(synth: OptionSynthesizer; context: string; urgency: int = 2; riskTolerance: int = 1): OptionSynthesis =
  ## Génère un menu d'options adapté au contexte.
  ## Urgence : 1 (faible) à 3 (critique)
  ## Tolérance au risque : 0 (nulle) à 3 (élevée)
  result.context = context
  let ctx = context.toLowerAscii()

  for t in synth.templates:
    var score = 0.5  # score de base

    # Ajustement selon urgence
    if urgency >= 3 and t.riskLevel <= 1:
      score += 0.2  # Options sûres privilégiées en crise
    elif urgency <= 1 and t.riskLevel >= 2:
      score -= 0.1  # Éviter le risque si pas urgent

    # Ajustement selon tolérance au risque
    if riskTolerance >= t.riskLevel:
      score += 0.15
    else:
      score -= 0.2

    # Mots-clés du contexte
    if ctx.find("insister") >= 0 or ctx.find("pression") >= 0:
      if t.id == "report_tactique" or t.id == "demande_clarification":
        score += 0.2

    if ctx.find("publique") >= 0 or ctx.find("diffusion") >= 0:
      if t.id == "documenter":
        score += 0.3

    if ctx.find("menace") >= 0 or ctx.find("risque") >= 0:
      if t.id == "acceptation_tactique":
        score += 0.2

    score = clamp(score, 0.0, 1.0)

    result.options.add(SynthesizedOption(
      id: t.id,
      label: t.label,
      action: t.action,
      riskLevel: t.riskLevel,
      riskDescription: t.riskDescription,
      benefit: t.benefit,
      whenToUse: t.whenToUse,
      relevanceScore: score
    ))

  # Trier par pertinence décroissante
  result.options.sort(proc(a, b: SynthesizedOption): int =
    cmp(b.relevanceScore, a.relevanceScore)
  )

  # Recommander les 3 meilleures
  for i in 0 ..< min(3, result.options.len):
    result.recommendedIds.add(result.options[i].id)

  result.summary = "Menu de " & $result.options.len & " options. Recommandations : " & result.recommendedIds.join(", ")

# ─── Formattage ───

proc toTable*(synthesis: OptionSynthesis): string =
  var res = "## Synthèse des options\n\n"
  res &= "Contexte : " & synthesis.context & "\n\n"
  res &= "| Option | Action | Risque | Bénéfice | Pertinence |\n"
  res &= "|--------|--------|--------|----------|------------|\n"
  for o in synthesis.options:
    let rec = if o.id in synthesis.recommendedIds: " ★" else: ""
    let riskStr = $("●".repeat(o.riskLevel + 1))
    res &= "| " & o.label & rec & " | " & o.action & " | " & riskStr & " | " & o.benefit & " | " & $(int(o.relevanceScore * 100)) & "% |\n"
  res &= "\n**Résumé** : " & synthesis.summary & "\n"
  return res

proc toJson*(synthesis: OptionSynthesis): JsonNode =
  var optArr = newJArray()
  for o in synthesis.options:
    optArr.add(%*{
      "id": o.id,
      "label": o.label,
      "action": o.action,
      "risk_level": o.riskLevel,
      "risk_description": o.riskDescription,
      "benefit": o.benefit,
      "when_to_use": o.whenToUse,
      "relevance_score": o.relevanceScore
    })
  %*{
    "context": synthesis.context,
    "options": optArr,
    "recommended_ids": synthesis.recommendedIds,
    "summary": synthesis.summary
  }

# ─── Tests rapides ───

when isMainModule:
  let synth = newOptionSynthesizer()
  let menu = synth.synthesize("Email groupé imposant des restrictions, urgence modérée", 2, 1)
  echo toTable(menu)
