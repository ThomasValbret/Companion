## Draft Assistant
## ==============
## Aide à la rédaction avec contexte historique, templates neutres,
## et apprentissage des patterns personnels de l'utilisateur.
## Sans référence à des personnes ou situations spécifiques.

import std/[json, strutils, tables, times, sequtils, algorithm]
import nimagent/messages

# ─── Types ───

type
  DraftTone* = enum
    dtFormal        ## Institutionnel, professionnel
    dtNeutral       ## Ni chaud ni froid, factuel
    dtWarm          ## Cordial sans emphase
    dtMinimal       ## Réponse la plus courte possible
    dtStructured    ## Formaté en points numérotés

  DraftConstraint* = enum
    dcNoApology      ## Pas d'excuse inutile
    dcNoJustification ## Pas de sur-explication
    dcPreserveFace   ## Préserver la face de l'interlocuteur
    dcPreserveSelf   ## Préserver sa propre position
    dcClarifyAsk     ## Demander explicitement une clarification
    dcDeferDecision  ## Reporter sans fermer la porte
    dcAcceptTactically ## Accepter sans se défaire

  DraftTemplate* = object
    name*: string
    tone*: DraftTone
    constraints*: set[DraftConstraint]
    systemPrompt*: string   ## Prompt système pour le LLM
    exampleInput*: string
    exampleOutput*: string

  DraftContext* = object
    originalText*: string    ## Texte reçu (email, message)
    analysisJson*: JsonNode  ## Résultat de CommunicationAnalyzer
    historicalContext*: seq[Message]  ## Échanges passés avec cette personne
    userIntent*: string      ## Ce que l'utilisateur veut communiquer
    preferredTone*: DraftTone
    activeConstraints*: set[DraftConstraint]

  DraftResult* = object
    drafts*: seq[tuple[label: string, text: string, risks: seq[string]]]
    selectedIndex*: int      ## -1 si aucun sélectionné
    metaCommentary*: string  ## Analyse de la structure des drafts

  DraftAssistant* = ref object
    templates*: Table[string, DraftTemplate]
    userPatterns*: Table[string, int]  ## Pattern → fréquence d'utilisation
    history*: seq[tuple[context: DraftContext, result: DraftResult, timestamp: Time]]

# ─── Templates par défaut ───

proc initDefaultTemplates(): Table[string, DraftTemplate] =
  result = initTable[string, DraftTemplate]()

  result["tactical_accept"] = DraftTemplate(
    name: "Acceptation tactique",
    tone: dtFormal,
    constraints: {dcAcceptTactically, dcPreserveSelf, dcNoJustification},
    systemPrompt: """Tu rédiges une réponse institutionnelle qui accepte une décision tout en conservant la dignité.
Règles :
- Pas d'excuse inutile
- Pas de sur-justification
- Mentionner sa propre lucidité sur la situation
- Projeter une continuité professionnelle positive
- Rester factuel, cordial, sans emphase""",
    exampleInput: "Message imposant des restrictions",
    exampleOutput: "Je comprends les circonstances et je vous remercie de l'accepter. Je serai scrupuleux dans le respect du cadre."
  )

  result["clarify_request"] = DraftTemplate(
    name: "Demande de clarification",
    tone: dtNeutral,
    constraints: {dcClarifyAsk, dcPreserveFace},
    systemPrompt: """Tu rédiges une demande de clarification factuelle, sans agressivité ni soumission.
Règles :
- Poser des questions précises sur les modalités concrètes
- Demander des dates, des noms, des conditions explicites
- Ne pas accepter implicitement une frame qui vous désavantage
- Rester dans le registre professionnel""",
    exampleInput: "Message ambigu avec report sans date",
    exampleOutput: "Pourriez-vous préciser la date du prochain point et les critères d'évaluation ?"
  )

  result["minimal_ack"] = DraftTemplate(
    name: "Accusé de réception minimal",
    tone: dtMinimal,
    constraints: {dcNoApology, dcNoJustification},
    systemPrompt: """Tu rédiges l'accusé de réception le plus court possible qui valide la réception sans engager plus.
Règles :
- Une seule phrase
- Pas de remerciement excessif
- Pas d'engagement implicite""",
    exampleInput: "Information ou consigne reçue",
    exampleOutput: "Reçu, je prends note."
  )

  result["structured_response"] = DraftTemplate(
    name: "Réponse structurée en points",
    tone: dtStructured,
    constraints: {dcPreserveSelf, dcClarifyAsk},
    systemPrompt: """Tu rédiges une réponse structurée en points numérotés pour traiter chaque élément séparément.
Règles :
- Chaque point traite un aspect distinct
- Les points factuels sont séparés des points relationnels
- Les questions de clarification sont isolées en fin de message""",
    exampleInput: "Message contenant plusieurs éléments",
    exampleOutput: "1. Concernant X : ...\n2. Concernant Y : ...\n3. Pour préciser : ..."
  )

  result["defer_tactically"] = DraftTemplate(
    name: "Report tactique",
    tone: dtFormal,
    constraints: {dcDeferDecision, dcPreserveSelf},
    systemPrompt: """Tu rédiges une réponse qui reporte une décision sans fermer la porte, tout en maintenant sa position.
Règles :
- Reconnaître la réception
- Indiquer que la réponse dépend d'éléments encore à définir
- Proposer une date ou une condition pour revenir sur le sujet
- Ne pas accepter de frame restrictive dans l'intervalle""",
    exampleInput: "Demande de décision immédiate sur un sujet complexe",
    exampleOutput: "Je prends note de votre demande. Je reviendrai vers vous d'ici le [date] avec les éléments nécessaires."
  )

# ─── Construction ───

proc newDraftAssistant*(): DraftAssistant =
  DraftAssistant(
    templates: initDefaultTemplates(),
    userPatterns: initTable[string, int](),
    history: @[]
  )

# ─── API publique ───

proc generateDrafts*(
  assistant: DraftAssistant;
  context: DraftContext;
  llmProvider: proc(prompt: string): string = nil
): DraftResult =
  ## Génère plusieurs versions de réponse selon les templates pertinents.
  var drafts: seq[tuple[label: string, text: string, risks: seq[string]]] = @[]

  # Sélection des templates pertinents selon l'analyse
  var selectedTemplates: seq[string] = @[]

  if context.analysisJson != nil:
    let ambScore = context.analysisJson{"ambiguityScore"}.getFloat(0.5)
    let hasDoubleBind = context.analysisJson{"patterns"}.anyIt(
      it{"pattern"}.getStr("").find("DoubleBind") >= 0
    )
    let hasDeferral = context.analysisJson{"patterns"}.anyIt(
      it{"pattern"}.getStr("").find("Deferral") >= 0
    )

    if hasDoubleBind:
      selectedTemplates.add("tactical_accept")
      selectedTemplates.add("defer_tactically")
    elif hasDeferral:
      selectedTemplates.add("clarify_request")
      selectedTemplates.add("defer_tactically")
    elif ambScore > 0.5:
      selectedTemplates.add("structured_response")
      selectedTemplates.add("clarify_request")
    else:
      selectedTemplates.add("minimal_ack")
      selectedTemplates.add("structured_response")

  # Fallback si aucun template sélectionné
  if selectedTemplates.len == 0:
    selectedTemplates = @["minimal_ack", "structured_response"]

  # Génération des drafts (si LLM fourni, sinon génération basique)
  for tmplName in selectedTemplates:
    if not assistant.templates.hasKey(tmplName): continue
    let tmpl = assistant.templates[tmplName]

    var text = ""
    var risks: seq[string] = @[]

    if llmProvider != nil:
      # Appel LLM avec le template
      let prompt = tmpl.systemPrompt & "\n\nTexte reçu : " & context.originalText &
                   "\n\nCe que l'utilisateur veut communiquer : " & context.userIntent &
                   "\n\nRédige la réponse :"
      text = llmProvider(prompt)
    else:
      # Génération basique sans LLM
      case tmplName:
      of "tactical_accept":
        text = "J'ai bien pris note de vos indications. Je comprends la prudence nécessaire et je vous remercie de l'accepter. Je serai scrupuleux dans le respect du cadre et des consignes."
        risks = @["Peut être perçu comme trop soumis", "Valide implicitement une frame restrictive"]
      of "clarify_request":
        text = "Merci pour ces précisions. Pourriez-vous me préciser les modalités concrètes et la date du prochain point ? Cela me permettra de m'organiser en conséquence."
        risks = @["Peut être perçu comme de la défensive", "L'autre peut refuser de préciser"]
      of "minimal_ack":
        text = "Reçu, je prends note."
        risks = @["Peut être perçu comme froid", "Ne crée pas de trace engagement"]
      of "structured_response":
        text = "Merci pour votre message.\n\n1. Concernant le cadre : je prends note des consignes.\n2. Concernant les modalités : pourriez-vous préciser les dates et critères ?\n3. Concernant la suite : je reste disponible pour en discuter."
        risks = @["Plus long, risque de sur-analyse perçu", "Sépare les éléments utilement"]
      of "defer_tactically":
        text = "Je prends note de votre demande. Je reviendrai vers vous d'ici la fin de la semaine avec les éléments nécessaires pour avancer sereinement."
        risks = @["Donne un délai qu'il faut tenir", "Maintient la position sans confrontation"]
      else:
        text = "Reçu."
        risks = @[]

    drafts.add((label: tmpl.name, text: text, risks: risks))

  result.drafts = drafts
  result.selectedIndex = -1
  result.metaCommentary = "Drafts générés selon l'analyse du message reçu. Chaque option a des risques/bénéfices distincts."

  # Archivage
  assistant.history.add((context: context, result: result, timestamp: getTime()))

proc selectDraft*(result: var DraftResult; index: int) =
  ## Sélectionne un draft (validation utilisateur).
  if index >= 0 and index < result.drafts.len:
    result.selectedIndex = index

proc toJson*(draftResult: DraftResult): JsonNode =
  var draftsArr = newJArray()
  for d in draftResult.drafts:
    draftsArr.add(%*{
      "label": d.label,
      "text": d.text,
      "risks": d.risks
    })
  %*{
    "drafts": draftsArr,
    "selectedIndex": draftResult.selectedIndex,
    "metaCommentary": draftResult.metaCommentary
  }

proc getHistory*(assistant: DraftAssistant; limit: int = 10): seq[tuple[context: DraftContext, result: DraftResult, timestamp: Time]] =
  ## Retourne les N dernières rédactions pour apprentissage.
  let start = max(0, assistant.history.len - limit)
  result = assistant.history[start .. ^1]

# ─── Tests rapides ───

when isMainModule:
  let assistant = newDraftAssistant()
  let analysis = %*{
    "ambiguityScore": 0.8,
    "patterns": [
      {"pattern": "cpDoubleBind", "confidence": 0.7},
      {"pattern": "cpDeferralNoDate", "confidence": 0.6}
    ]
  }
  let ctx = DraftContext(
    originalText: "Message test imposant des restrictions",
    analysisJson: analysis,
    historicalContext: @[],
    userIntent: "Accepter sans me défaire",
    preferredTone: dtFormal,
    activeConstraints: {dcAcceptTactically, dcPreserveSelf}
  )
  let res = assistant.generateDrafts(ctx)
  for i, d in res.drafts:
    echo i, ". ", d.label, " :\n", d.text, "\n  Risques : ", d.risks.join(", "), "\n"
