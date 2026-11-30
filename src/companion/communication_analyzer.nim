## Communication Analyzer
## ======================
## Module d'analyse de texte neutre pour détection de patterns linguistiques.
## Sans référence à des personnes ou situations spécifiques.
## Utilisable pour l'aide à la médiation, l'analyse d'emails, la rédaction.

import std/[json, strutils, algorithm, math]
import skill_parser

# ─── Types ───

type
  CommPattern* = enum
    cpDirectStatement      ## Énoncé direct, littéral
    cpIndirectHint         ## Suggestion / allusion indirecte
    cpConditionalRequest   ## Demande masquée sous condition
    cpNegationDiluted      ## Négation adoucie ("pas tout à fait")
    cpDeferralNoDate       ## Report sans date concrète
    cpOverJustification    ## Sur-explication défensive
    cpRegisterShift        ## Changement soudain de registre (tu/vous)
    cpCordialInstrumental  ## Politesse qui masque une obligation
    cpGroupAddress         ## Adresse publique / mise en spectacle
    cpAuthorityReference   ## Invocat° d'autorité externe justifiante
    cpProbationFrame       ## Mise en probation / gradation infantilisante
    cpDoubleBind           ## Piège où toute réponse confirme l'étiquette
    cpUncertain            ## Pattern non identifié

  PatternMatch* = object
    pattern*: CommPattern
    text*: string           ## Texte détecté
    confidence*: float      ## 0.0–1.0
    position*: tuple[start, stop: int]
    explanation*: string    ## Description neutre du pattern

  CommAnalysis* = object
    sourceText*: string
    patterns*: seq[PatternMatch]
    directnessScore*: float   ## 0.0 = très indirect, 1.0 = très direct
    ambiguityScore*: float    ## 0.0 = clair, 1.0 = très ambigu
    suggestions*: seq[string]   ## Questions ou pistes de réflexion neutres

  AnalyzerConfig* = object
    enableAllPatterns*: bool
    activePatterns*: set[CommPattern]
    minConfidence*: float

# ─── Configuration par défaut ───

proc defaultAnalyzerConfig*(): AnalyzerConfig =
  AnalyzerConfig(
    enableAllPatterns: true,
    activePatterns: {cpDirectStatement..cpUncertain},
    minConfidence: 0.3
  )

# ─── Règles de détection (regex + heuristique) ───

proc detectPatterns(text: string; config: AnalyzerConfig): seq[PatternMatch] =
  let t = text.toLowerAscii()
  var matches: seq[PatternMatch] = @[]

  # 1. Négation diluée
  if cpNegationDiluted in config.activePatterns:
    let negPatterns = [
      ("pas tout à fait", 0.7),
      ("pas forcément", 0.7),
      ("pas vraiment", 0.6),
      ("pas exactement", 0.6),
      ("pas totalement", 0.6)
    ]
    for (pat, conf) in negPatterns:
      let idx = t.find(pat)
      if idx >= 0:
        matches.add(PatternMatch(
          pattern: cpNegationDiluted,
          text: pat,
          confidence: conf,
          position: (idx, idx + pat.len),
          explanation: "Négation adoucie qui atténue sans rejeter explicitement"
        ))

  # 2. Report sans date
  if cpDeferralNoDate in config.activePatterns:
    let deferPatterns = [
      ("on verra", 0.8),
      ("on en reparlera", 0.8),
      ("il faudra en reparler", 0.8),
      ("nous ferons le point", 0.7),
      ("on verra ça plus tard", 0.7)
    ]
    for (pat, conf) in deferPatterns:
      let idx = t.find(pat)
      if idx >= 0:
        matches.add(PatternMatch(
          pattern: cpDeferralNoDate,
          text: pat,
          confidence: conf,
          position: (idx, idx + pat.len),
          explanation: "Report de décision sans date concrète, souvent politesse pour 'non temporaire'"
        ))

  # 3. Sur-justification
  if cpOverJustification in config.activePatterns:
    # Compte la densité de justifications par longueur
    let justWords = ["parce que", "car", "en raison de", "étant donné que",
                     "du fait que", "compte tenu de"]
    var justCount = 0
    for w in justWords:
      if t.find(w) >= 0: justCount += 1
    if justCount >= 2 and text.len > 200:
      matches.add(PatternMatch(
        pattern: cpOverJustification,
        text: "Multiple justifications détectées",
        confidence: min(0.8, 0.4 + float(justCount) * 0.15),
        position: (0, min(50, text.len)),
        explanation: "Densité élevée de justifications, possible défensivité"
      ))

  # 4. Politesse instrumentale / obligation masquée
  if cpCordialInstrumental in config.activePatterns:
    let cordPatterns = [
      ("je remercie d'avance", 0.8),
      ("je vous remercie de", 0.7),
      ("je compte sur votre", 0.7),
      ("il est attendu que", 0.8)
    ]
    for (pat, conf) in cordPatterns:
      let idx = t.find(pat)
      if idx >= 0:
        matches.add(PatternMatch(
          pattern: cpCordialInstrumental,
          text: pat,
          confidence: conf,
          position: (idx, idx + pat.len),
          explanation: "Formule polie qui masque une obligation ou un ordre"
        ))

  # 5. Référence autorité externe
  if cpAuthorityReference in config.activePatterns:
    let authPatterns = [
      ("compte tenu de", 0.6),
      ("sur recommandation de", 0.8),
      ("conformément aux recommandations", 0.8),
      ("à la demande de", 0.7)
    ]
    for (pat, conf) in authPatterns:
      let idx = t.find(pat)
      if idx >= 0:
        matches.add(PatternMatch(
          pattern: cpAuthorityReference,
          text: pat,
          confidence: conf,
          position: (idx, idx + pat.len),
          explanation: "Invocat° d'une autorité externe pour légitimer une décision"
        ))

  # 6. Mise en probation / gradation
  if cpProbationFrame in config.activePatterns:
    let probPatterns = [
      ("première semaine", 0.6),
      ("dans un premier temps", 0.7),
      ("nous ferons le point", 0.6),
      ("avant d'adapter", 0.7),
      ("en présence de", 0.6)
    ]
    for (pat, conf) in probPatterns:
      let idx = t.find(pat)
      if idx >= 0:
        matches.add(PatternMatch(
          pattern: cpProbationFrame,
          text: pat,
          confidence: conf,
          position: (idx, idx + pat.len),
          explanation: "Gradation restrictive qui limite l'autonomie sous couvert de prudence"
        ))

  # 7. Double bind (piège communicationnel)
  if cpDoubleBind in config.activePatterns:
    # Détection simple : présence simultanée de contrainte + politesse + absence d'alternative
    let hasConstraint = t.find("doit") >= 0 or t.find("obligé") >= 0 or t.find("consigne") >= 0
    let hasPolite = t.find("merci") >= 0 or t.find("bien à vous") >= 0 or t.find("cordialement") >= 0
    let noAlternative = t.find("sinon") < 0 and t.find("alternative") < 0 and t.find("ou") < 0
    if hasConstraint and hasPolite and noAlternative and text.len > 100:
      matches.add(PatternMatch(
        pattern: cpDoubleBind,
        text: "Contrainte + politesse sans alternative",
        confidence: 0.6,
        position: (0, min(60, text.len)),
        explanation: "Structure où accepter ou refuser confirme la position inférieure"
      ))

  # 8. Adresse publique / mise en spectacle
  if cpGroupAddress in config.activePatterns:
    # Heuristique : nombre de salutations formelles ou de mentions de rôles
    let roleMentions = ["dr ", "docteur", "professeur", "madame", "monsieur",
                        "secrétaire", "cadre de santé"]
    var roleCount = 0
    for r in roleMentions:
      if t.find(r) >= 0: roleCount += 1
    if roleCount >= 3 and text.len > 200:
      matches.add(PatternMatch(
        pattern: cpGroupAddress,
        text: "Multiple références institutionnelles",
        confidence: min(0.8, 0.5 + float(roleCount) * 0.1),
        position: (0, min(80, text.len)),
        explanation: "Nombreuses références hiérarchiques, possible sur-institutionnalisation"
      ))

  # 9. Changement de registre
  if cpRegisterShift in config.activePatterns:
    let hasTu = t.find("tu ") >= 0 or t.find("tu,") >= 0 or t.find("tu.") >= 0
    let hasVous = t.find("vous ") >= 0 or t.find("vous,") >= 0
    if hasTu and hasVous and text.len > 100:
      matches.add(PatternMatch(
        pattern: cpRegisterShift,
        text: "Alternance tu/vous",
        confidence: 0.6,
        position: (0, min(60, text.len)),
        explanation: "Changement de registre de tutoiement/vouvoiement, marqueur de distanciation ou réapprochement"
      ))

  # 10. Énoncé direct (baseline)
  if cpDirectStatement in config.activePatterns:
    let directPatterns = ["je veux", "je demande", "il faut", "vous devez",
                          "c'est obligatoire", "ce n'est pas possible"]
    for pat in directPatterns:
      let idx = t.find(pat)
      if idx >= 0:
        matches.add(PatternMatch(
          pattern: cpDirectStatement,
          text: pat,
          confidence: 0.9,
          position: (idx, idx + pat.len),
          explanation: "Énoncé direct sans fioriture, communication littérale"
        ))

  # Trier par position
  matches.sort(proc(a, b: PatternMatch): int = cmp(a.position.start, b.position.start))
  result = matches

# ─── Scoring global ───

proc computeScores(analysis: var CommAnalysis) =
  var directCount = 0
  var indirectCount = 0
  for m in analysis.patterns:
    case m.pattern:
    of cpDirectStatement: directCount += 1
    of cpIndirectHint, cpConditionalRequest, cpDeferralNoDate,
       cpNegationDiluted, cpCordialInstrumental: indirectCount += 1
    else: discard

  let total = directCount + indirectCount
  if total > 0:
    analysis.directnessScore = float(directCount) / float(total)
    analysis.ambiguityScore = float(indirectCount) / float(total)
  else:
    analysis.directnessScore = 0.5
    analysis.ambiguityScore = 0.5

# ─── Suggestions neutres ───

proc generateSuggestions(analysis: CommAnalysis): seq[string] =
  var suggestions: seq[string] = @[]

  if analysis.ambiguityScore > 0.6:
    suggestions.add("Le texte contient plusieurs éléments indirects. Quelles questions factuelles pourraient lever l'ambiguïté ?")

  var hasDoubleBind = false
  for m in analysis.patterns:
    if m.pattern == cpDoubleBind: hasDoubleBind = true

  if hasDoubleBind:
    suggestions.add("Pattern détecté : toute réponse (acceptation ou refus) risque de confirmer la position imposée. Quelles options de sortie latérale existent ?")

  var hasDeferral = false
  for m in analysis.patterns:
    if m.pattern == cpDeferralNoDate: hasDeferral = true
  if hasDeferral:
    suggestions.add("Un report sans date a été détecté. Demander une date ou une condition concrète pourrait clarifier l'engagement réel.")

  var hasAuthority = false
  for m in analysis.patterns:
    if m.pattern == cpAuthorityReference: hasAuthority = true
  if hasAuthority:
    suggestions.add("Une autorité externe est invoquée. Quelle est la portée exacte de cette référence ? Est-elle obligatoire ou informative ?")

  if suggestions.len == 0:
    suggestions.add("Aucun pattern ambigu majeur détecté. Le texte semble relativement direct.")

  result = suggestions

# ─── API publique ───

proc analyzeText*(text: string; config: AnalyzerConfig = defaultAnalyzerConfig()): CommAnalysis =
  ## Analyse un texte et retourne les patterns détectés avec scores globaux.
  result.sourceText = text
  result.patterns = detectPatterns(text, config)
  result.computeScores()
  result.suggestions = generateSuggestions(result)

proc toJson*(analysis: CommAnalysis): JsonNode =
  var patternsArr = newJArray()
  for m in analysis.patterns:
    patternsArr.add(%*{
      "pattern": $m.pattern,
      "text": m.text,
      "confidence": m.confidence,
      "position": {"start": m.position.start, "stop": m.position.stop},
      "explanation": m.explanation
    })
  %*{
    "directnessScore": analysis.directnessScore,
    "ambiguityScore": analysis.ambiguityScore,
    "patterns": patternsArr,
    "suggestions": analysis.suggestions
  }

proc summary*(analysis: CommAnalysis): string =
  ## Résumé textuel lisible par un humain.
  result = "Analyse de communication\n"
  result &= "======================\n"
  result &= "Score de directivité : " & $(int(analysis.directnessScore * 100)) & "%\n"
  result &= "Score d'ambiguïté   : " & $(int(analysis.ambiguityScore * 100)) & "%\n"
  result &= "Patterns détectés   : " & $analysis.patterns.len & "\n\n"
  for m in analysis.patterns:
    result &= "• " & $m.pattern & " (confiance " & $(int(m.confidence * 100)) & "%)\n"
    result &= "  Texte : \"" & m.text & "\"\n"
    result &= "  Note  : " & m.explanation & "\n\n"
  result &= "Suggestions :\n"
  for s in analysis.suggestions:
    result &= "→ " & s & "\n"

# ─── Analyse contextuelle enrichie (skills YAML/JSON) ───

type
  SkillPatternMatch* = object
    skillName*: string
    patternId*: string
    patternName*: string
    said*: string
    done*: string
    riskLevel*: RiskLevel
    structuralRule*: StructuralRule
    confidence*: float

  ContextualAnalysis* = object
    baseAnalysis*: CommAnalysis
    skillMatches*: seq[SkillPatternMatch]
    skillOptions*: seq[SkillOption]
    contextLabel*: string
    contextCharacteristics*: seq[string]

proc analyzeWithSkill*(
  text: string;
  skill: ContextSkill;
  config: AnalyzerConfig = defaultAnalyzerConfig();
  maxRisk: int = 2
): ContextualAnalysis =
  ## Analyse un texte en combinant l'analyse heuristique générique
  ## avec les patterns du skill contextuel chargé.
  result.baseAnalysis = analyzeText(text, config)
  result.contextLabel = skill.domain.label
  result.contextCharacteristics = skill.domain.characteristics

  # Matching des patterns du skill
  let matched = skill.matchPatterns(text)
  for p in matched:
    result.skillMatches.add(SkillPatternMatch(
      skillName: skill.name,
      patternId: p.id,
      patternName: p.name,
      said: p.said,
      done: p.done,
      riskLevel: p.riskLevel,
      structuralRule: p.structuralRule,
      confidence: 0.85
    ))

  # Suggestions d'options filtrées par risque
  result.skillOptions = skill.suggestOptions(maxRisk)

proc toJson*(analysis: ContextualAnalysis): JsonNode =
  var matchesArr = newJArray()
  for m in analysis.skillMatches:
    matchesArr.add(%*{
      "skillName": m.skillName,
      "patternId": m.patternId,
      "patternName": m.patternName,
      "said": m.said,
      "done": m.done,
      "riskLevel": $m.riskLevel,
      "structuralRule": $m.structuralRule,
      "confidence": m.confidence
    })
  var optionsArr = newJArray()
  for o in analysis.skillOptions:
    optionsArr.add(%*{
      "id": o.id,
      "label": o.label,
      "action": o.action,
      "risk": o.risk,
      "benefit": o.benefit,
      "when": o.whenText
    })
  %*{
    "baseAnalysis": analysis.baseAnalysis.toJson(),
    "skillMatches": matchesArr,
    "skillOptions": optionsArr,
    "contextLabel": analysis.contextLabel,
    "contextCharacteristics": analysis.contextCharacteristics
  }

proc summary*(analysis: ContextualAnalysis): string =
  ## Résumé textuel enrichi avec le contexte skill.
  result = summary(analysis.baseAnalysis)
  result &= "\n--- Contexte : " & analysis.contextLabel & " ---\n"
  result &= "Caractéristiques : " & analysis.contextCharacteristics.join(", ") & "\n"
  result &= "Patterns de contexte détectés : " & $analysis.skillMatches.len & "\n\n"
  for m in analysis.skillMatches:
    result &= "• [" & $m.structuralRule & "] " & m.patternName & "\n"
    result &= "  Dit : \"" & m.said & "\"\n"
    result &= "  Fait : " & m.done & "\n"
    result &= "  Risque : " & $m.riskLevel & "\n\n"
  result &= "Options suggérées :\n"
  for o in analysis.skillOptions:
    result &= "→ [" & $o.risk & "] " & o.label & " : " & o.action & "\n"
    result &= "   Bénéfice : " & o.benefit & " | Quand : " & o.whenText & "\n\n"

# ─── Tests rapides (compilation-only) ───

when isMainModule:
  let sample = """Cher collègue,
  Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
  Bien à vous."""

  let analysis = analyzeText(sample)
  echo summary(analysis)
