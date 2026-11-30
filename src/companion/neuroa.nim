## NeuroA Companion
## ================
## Intégration des modules d'aide à la communication pour neuro-atypiques.
## Charge les skills JSON et coordonne les analyseurs.

import std/[json, strutils, os]
import literal_decoder
import nt_certainty
import reception_reader
import option_synthesizer
import communication_analyzer
import draft_assistant
import journal_manager
import companion
import skill_parser

export literal_decoder
export nt_certainty
export reception_reader
export option_synthesizer
export communication_analyzer
export draft_assistant
export journal_manager
export companion
export skill_parser

# ─── Types ───

type
  NeuroAConfig* = object
    skillsDir*: string
    enableLiteralDecoder*: bool
    enableNTCertainty*: bool
    enableReceptionReader*: bool
    enableOptionSynthesizer*: bool
    enableCommAnalyzer*: bool
    enableDrafts*: bool
    enableJournal*: bool
    defaultRiskTolerance*: int       ## 0–3
    defaultUrgency*: int              ## 1–3

  NeuroASession* = ref object
    config*: NeuroAConfig
    literalDecoder*: LiteralDecoder
    ntCertainty*: NTCertaintyModel
    receptionReader*: ReceptionReader
    optionSynthesizer*: OptionSynthesizer
    commAnalyzer*: AnalyzerConfig
    draftAssistant*: DraftAssistant
    journal*: JournalManager
    toolkit*: CompanionToolkit
    skillLibrary*: SkillLibrary

# ─── Configuration ───

proc defaultNeuroAConfig*(skillsDir: string = ""): NeuroAConfig =
  let dir = if skillsDir.len > 0: skillsDir
            else: currentSourcePath.parentDir / "skills"
  NeuroAConfig(
    skillsDir: dir,
    enableLiteralDecoder: true,
    enableNTCertainty: true,
    enableReceptionReader: true,
    enableOptionSynthesizer: true,
    enableCommAnalyzer: true,
    enableDrafts: true,
    enableJournal: true,
    defaultRiskTolerance: 1,
    defaultUrgency: 2
  )

# ─── Session ───

proc newNeuroASession*(config: NeuroAConfig = defaultNeuroAConfig()): NeuroASession =
  result = NeuroASession(
    config: config,
    literalDecoder: newLiteralDecoder(config.skillsDir / "literal_patterns.json"),
    ntCertainty: newNTCertaintyModel(config.skillsDir / "hypothesis_frames.json"),
    receptionReader: newReceptionReader(config.skillsDir / "reception_frames.json"),
    optionSynthesizer: newOptionSynthesizer(config.skillsDir / "option_templates.json"),
    commAnalyzer: defaultAnalyzerConfig(),
    draftAssistant: newDraftAssistant(),
    journal: newJournalManager("neuroa_journal.json"),
    toolkit: newCompanionToolkit(),
    skillLibrary: newSkillLibrary()
  )
  # Chargement des skills contextuels YAML/JSON
  let skillsDir = config.skillsDir.parentDir / "skills" / "json"
  result.skillLibrary.loadDefaultSkills(skillsDir)

# ─── Pipeline complet ───

proc analyzeText*(session: NeuroASession; text: string): JsonNode =
  ## Pipeline complet : analyse structurée d'un texte reçu.
  var res = newJObject()

  if session.config.enableCommAnalyzer:
    let comm = analyzeText(text, session.commAnalyzer)
    res["communication_analysis"] = comm.toJson()

  if session.config.enableLiteralDecoder and session.literalDecoder.loaded:
    let decoded = session.literalDecoder.decode(text)
    res["literal_decode"] = decoded.toJson()

  if session.config.enableNTCertainty and session.ntCertainty.loaded:
    let cert = session.ntCertainty.evaluate(text)
    res["certainty_analysis"] = cert.toJson()

  return res

proc analyzeOwnText*(session: NeuroASession; text: string): JsonNode =
  ## Analyse du texte de l'utilisateur (réception reader).
  var res = newJObject()

  if session.config.enableReceptionReader and session.receptionReader.loaded:
    let read = session.receptionReader.analyze(text)
    res["reception_read"] = read.toJson()

  return res

proc synthesizeOptions*(session: NeuroASession; context: string): OptionSynthesis =
  if session.config.enableOptionSynthesizer and session.optionSynthesizer.loaded:
    result = session.optionSynthesizer.synthesize(context, session.config.defaultUrgency, session.config.defaultRiskTolerance)
  else:
    result = OptionSynthesis(context: context, options: @[], recommendedIds: @[], summary: "Synthesizer non chargé")

proc fullPipeline*(
  session: NeuroASession;
  receivedText: string;
  ownText: string = "";
  userIntent: string = ""
): JsonNode =
  ## Pipeline complet : texte reçu + texte propre + brouillons + options.
  var res = newJObject()

  # 1. Analyse du texte reçu
  res["incoming_analysis"] = session.analyzeText(receivedText)

  # 2. Analyse du texte propre
  if ownText.len > 0:
    res["own_analysis"] = session.analyzeOwnText(ownText)

  # 3. Brouillons
  if session.config.enableDrafts:
    let drafts = session.toolkit.session.analyzeAndDraft(receivedText, userIntent)
    res["drafts"] = drafts.toJson()

  # 4. Options
  if session.config.enableOptionSynthesizer:
    let options = session.synthesizeOptions(receivedText)
    res["options"] = options.toJson()

  return res

# ─── Helpers haut niveau ───

proc decodeLiteral*(session: NeuroASession; text: string): LiteralDecodeResult =
  if session.config.enableLiteralDecoder and session.literalDecoder.loaded:
    result = session.literalDecoder.decode(text)
  else:
    result = LiteralDecodeResult(sourceText: text, rows: @[], summary: "Décodeur non chargé")

proc evaluateHypotheses*(session: NeuroASession; text: string): CertaintyAnalysis =
  if session.config.enableNTCertainty and session.ntCertainty.loaded:
    result = session.ntCertainty.evaluate(text)
  else:
    result = CertaintyAnalysis(sourceText: text, hypotheses: @[], dominantVerdict: "Modèle non chargé", overallConfidence: 0.0)

proc readReception*(session: NeuroASession; text: string): ReceptionReadResult =
  if session.config.enableReceptionReader and session.receptionReader.loaded:
    result = session.receptionReader.analyze(text)
  else:
    result = ReceptionReadResult(sourceText: text, phrases: @[], summary: "Reader non chargé")

proc getOptions*(session: NeuroASession; context: string): OptionSynthesis =
  result = session.synthesizeOptions(context)

# ─── Analyse contextuelle (skills YAML/JSON) ───

proc analyzeWithContext*(
  session: NeuroASession;
  text: string;
  contextName: string;
  maxRisk: int = 2
): ContextualAnalysis =
  ## Analyse un texte avec le skill contextuel spécifié (ex: "tech", "medical", "family_meal").
  ## Combine l'analyse heuristique générique avec les patterns du skill.
  let skillOpt = session.skillLibrary.getSkill(contextName)
  if skillOpt.isSome:
    let skill = skillOpt.get()
    result = analyzeWithSkill(text, skill, session.commAnalyzer, maxRisk)
  else:
    # Fallback : analyse de base sans skill
    result = ContextualAnalysis(
      baseAnalysis: analyzeText(text, session.commAnalyzer),
      skillMatches: @[],
      skillOptions: @[],
      contextLabel: "Générique (skill '" & contextName & "' non trouvé)",
      contextCharacteristics: @[]
    )

proc suggestOptionsForContext*(
  session: NeuroASession;
  contextName: string;
  maxRisk: int = 2
): seq[SkillOption] =
  ## Retourne les options suggérées pour un contexte donné.
  let skillOpt = session.skillLibrary.getSkill(contextName)
  if skillOpt.isSome:
    result = skillOpt.get().suggestOptions(maxRisk)

proc listAvailableContexts*(session: NeuroASession): seq[string] =
  ## Liste les contextes (skills) disponibles.
  result = session.skillLibrary.listAvailableSkills()

proc fullPipelineWithContext*(
  session: NeuroASession;
  receivedText: string;
  contextName: string = "";
  ownText: string = "";
  userIntent: string = ""
): JsonNode =
  ## Pipeline complet avec analyse contextuelle enrichie.
  var res = newJObject()

  # 1. Analyse contextuelle si un contexte est spécifié
  if contextName.len > 0:
    res["contextual_analysis"] = session.analyzeWithContext(receivedText, contextName).toJson()
  else:
    res["incoming_analysis"] = session.analyzeText(receivedText)

  # 2. Analyse du texte propre
  if ownText.len > 0:
    res["own_analysis"] = session.analyzeOwnText(ownText)

  # 3. Brouillons
  if session.config.enableDrafts:
    let drafts = session.toolkit.session.analyzeAndDraft(receivedText, userIntent)
    res["drafts"] = drafts.toJson()

  # 4. Options
  if session.config.enableOptionSynthesizer:
    let options = session.synthesizeOptions(receivedText)
    res["options"] = options.toJson()

  # 5. Options du skill contextuel
  if contextName.len > 0:
    let skillOptions = session.suggestOptionsForContext(contextName)
    var soArr = newJArray()
    for o in skillOptions:
      soArr.add(%*{
        "id": o.id, "label": o.label, "action": o.action,
        "risk": o.risk, "benefit": o.benefit, "when": o.whenText
      })
    res["skill_options"] = soArr

  return res

# ─── Tests rapides ───

when isMainModule:
  let session = newNeuroASession()
  let sample = """Cher collègue,
Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
Bien à vous."""

  echo "=== Décodeur Littéral ==="
  let decoded = session.decodeLiteral(sample)
  echo toTable(decoded)

  echo "\n=== Évaluation des hypothèses ==="
  let cert = session.evaluateHypotheses(sample)
  echo toTable(cert)

  echo "\n=== Options ==="
  let opts = session.getOptions(sample)
  echo toTable(opts)
