## Companion Integration Module
## =============================
## Super-agent compagnon pour analyse de communication,
## rédaction assistée et journal structuré.

import std/[json, strutils, tables, times, sequtils, algorithm, os]
import communication_analyzer
import draft_assistant
import journal_manager
import skill_parser

export communication_analyzer
export draft_assistant
export journal_manager
export skill_parser

# ─── Types ───

type
  CompanionConfig* = object
    journalPath*: string
    enableAnalyzer*: bool
    enableDrafts*: bool
    enableJournal*: bool
    defaultDraftTone*: DraftTone
    activeConstraints*: set[DraftConstraint]

  CompanionSession* = ref object
    config*: CompanionConfig
    journal*: JournalManager
    analyzer*: AnalyzerConfig
    draftAssistant*: DraftAssistant
    lastAnalysis*: CommAnalysis
    lastDrafts*: DraftResult
    skillLibrary*: SkillLibrary

  ReminderEntry* = object
    id*: int64
    title*: string
    dueAt*: DateTime
    category*: string
    priority*: int          ## 1-5
    done*: bool

  CompanionToolkit* = ref object
    session*: CompanionSession
    reminders*: seq[ReminderEntry]
    reminderPath*: string
    skillLibrary*: SkillLibrary

# ─── Configuration ───

proc defaultCompanionConfig*(): CompanionConfig =
  CompanionConfig(
    journalPath: "companion_journal.json",
    enableAnalyzer: true,
    enableDrafts: true,
    enableJournal: true,
    defaultDraftTone: dtNeutral,
    activeConstraints: {dcNoApology, dcPreserveSelf}
  )

# ─── Session ───

proc newCompanionSession*(config: CompanionConfig = defaultCompanionConfig()): CompanionSession =
  result = CompanionSession(
    config: config,
    journal: newJournalManager(config.journalPath),
    analyzer: defaultAnalyzerConfig(),
    draftAssistant: newDraftAssistant(),
    lastAnalysis: CommAnalysis(),
    lastDrafts: DraftResult(),
    skillLibrary: newSkillLibrary()
  )
  # Chargement des skills contextuels
  let skillsDir = currentSourcePath.parentDir / "skills" / "json"
  result.skillLibrary.loadDefaultSkills(skillsDir)

# ─── Pipeline : Analyse → Brouillons ───

proc analyzeAndDraft*(
  session: CompanionSession;
  receivedText: string;
  userIntent: string = "";
  preferredTone: DraftTone = dtNeutral;
  llmProvider: proc(prompt: string): string = nil
): DraftResult =
  ## Pipeline complet : analyse du texte reçu + génération de brouillons.
  if session.config.enableAnalyzer:
    session.lastAnalysis = analyzeText(receivedText, session.analyzer)

  if session.config.enableDrafts:
    let ctx = DraftContext(
      originalText: receivedText,
      analysisJson: session.lastAnalysis.toJson(),
      historicalContext: @[],
      userIntent: userIntent,
      preferredTone: preferredTone,
      activeConstraints: session.config.activeConstraints
    )
    session.lastDrafts = session.draftAssistant.generateDrafts(ctx, llmProvider)
    result = session.lastDrafts

proc analyzeAndDraftJson*(
  session: CompanionSession;
  receivedText: string;
  userIntent: string = "";
  preferredTone: DraftTone = dtNeutral
): JsonNode =
  ## Version JSON du pipeline (pour outils/agent).
  let drafts = session.analyzeAndDraft(receivedText, userIntent, preferredTone)
  result = drafts.toJson()
  result["analysis"] = session.lastAnalysis.toJson()

# ─── Journal rapide ───

proc logInteraction*(
  session: CompanionSession;
  category: string;
  title: string;
  whatHappened: string;
  myReading: string;
  myAction: string;
  outcome: string = "";
  mood: int = 0;
  energy: int = 3;
  tags: seq[string] = @[]
): int64 =
  ## Journalise une interaction via le template rapide.
  result = session.journal.createInteractionEntry(
    category, title, whatHappened, myReading, myAction, outcome, mood, energy, tags
  )

proc logReflection*(
  session: CompanionSession;
  category: string;
  title: string;
  context: string;
  whatIDid: string;
  whatWorked: string;
  whatDidnt: string;
  nextTime: string
): int64 =
  ## Journalise une réflexion post-hoc.
  result = session.journal.createReflectionEntry(
    category, title, context, whatIDid, whatWorked, whatDidnt, nextTime
  )

# ─── Reminders (JSON fallback) ───

proc loadReminders(tk: CompanionToolkit) =
  if fileExists(tk.reminderPath):
    try:
      let data = parseFile(tk.reminderPath)
      if data.kind == JArray:
        for item in data:
          tk.reminders.add(ReminderEntry(
            id: item{"id"}.getBiggestInt(0),
            title: item{"title"}.getStr(""),
            dueAt: parse(item{"dueAt"}.getStr(""), "yyyy-MM-dd HH:mm:ss"),
            category: item{"category"}.getStr(""),
            priority: item{"priority"}.getInt(3),
            done: item{"done"}.getBool(false)
          ))
    except:
      discard

proc saveReminders(tk: CompanionToolkit) =
  var arr = newJArray()
  for r in tk.reminders:
    arr.add(%*{
      "id": r.id,
      "title": r.title,
      "dueAt": r.dueAt.format("yyyy-MM-dd HH:mm:ss"),
      "category": r.category,
      "priority": r.priority,
      "done": r.done
    })
  writeFile(tk.reminderPath, pretty(arr))

proc newCompanionToolkit*(config: CompanionConfig = defaultCompanionConfig()): CompanionToolkit =
  let sess = newCompanionSession(config)
  result = CompanionToolkit(
    session: sess,
    reminders: @[],
    reminderPath: config.journalPath.changeFileExt("reminders.json"),
    skillLibrary: sess.skillLibrary
  )
  result.loadReminders()

proc addReminder*(
  tk: CompanionToolkit;
  title: string;
  dueAt: DateTime;
  category: string = "general";
  priority: int = 3
): int64 =
  let id = getTime().toUnix()
  tk.reminders.add(ReminderEntry(
    id: id,
    title: title,
    dueAt: dueAt,
    category: category,
    priority: priority,
    done: false
  ))
  tk.saveReminders()
  result = id

proc listActiveReminders*(tk: CompanionToolkit): seq[ReminderEntry] =
  let now = times.now()
  result = tk.reminders.filterIt(not it.done and it.dueAt <= now + 1.days)
  result.sort(proc(a, b: ReminderEntry): int = cmp(a.dueAt, b.dueAt))

proc completeReminder*(tk: CompanionToolkit; id: int64) =
  for r in tk.reminders.mitems:
    if r.id == id:
      r.done = true
      break
  tk.saveReminders()

# ─── Analyse contextuelle (skills YAML/JSON) ───

proc analyzeWithContext*(
  session: CompanionSession;
  text: string;
  contextName: string;
  maxRisk: int = 2
): ContextualAnalysis =
  ## Analyse un texte avec le skill contextuel spécifié.
  let skillOpt = session.skillLibrary.getSkill(contextName)
  if skillOpt.isSome:
    let skill = skillOpt.get()
    result = analyzeWithSkill(text, skill, session.analyzer, maxRisk)
  else:
    result = ContextualAnalysis(
      baseAnalysis: analyzeText(text, session.analyzer),
      skillMatches: @[],
      skillOptions: @[],
      contextLabel: "Générique (skill '" & contextName & "' non trouvé)",
      contextCharacteristics: @[]
    )

proc listAvailableContexts*(session: CompanionSession): seq[string] =
  ## Liste les contextes (skills) disponibles.
  result = session.skillLibrary.listAvailableSkills()

proc listAvailableContexts*(tk: CompanionToolkit): seq[string] =
  ## Liste les contextes disponibles via le toolkit.
  result = tk.skillLibrary.listAvailableSkills()

proc getSkillOptions*(
  session: CompanionSession;
  contextName: string;
  maxRisk: int = 2
): seq[SkillOption] =
  ## Retourne les options suggérées pour un contexte.
  let skillOpt = session.skillLibrary.getSkill(contextName)
  if skillOpt.isSome:
    result = skillOpt.get().suggestOptions(maxRisk)

proc getSkillOptions*(
  tk: CompanionToolkit;
  contextName: string;
  maxRisk: int = 2
): seq[SkillOption] =
  ## Retourne les options suggérées pour un contexte via le toolkit.
  let skillOpt = tk.skillLibrary.getSkill(contextName)
  if skillOpt.isSome:
    result = skillOpt.get().suggestOptions(maxRisk)

# ─── Helpers haut niveau ───

proc summarizeDay*(session: CompanionSession): string =
  ## Résumé textuel de la journée (stats + rappels).
  let stats = session.journal.getStats(1)
  result = "Résumé du jour\n"
  result &= "==============\n"
  result &= "Entrées : " & $stats.totalEntries & "\n"
  result &= "Humeur moyenne : " & $(int(stats.averageMood * 10) / 10) & "\n"
  result &= "Énergie moyenne : " & $(int(stats.averageEnergy * 10) / 10) & "\n"

proc exportJournal*(session: CompanionSession; path: string) =
  session.journal.exportToJson(path)

# ─── Tests rapides ───

when isMainModule:
  let tk = newCompanionToolkit()
  echo "Companion prêt."

  let sample = """Cher collègue,
Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
Bien à vous."""

  let drafts = tk.session.analyzeAndDraft(sample, "Accepter sans me défaire")
  echo "\n=== Analyse ==="
  echo summary(tk.session.lastAnalysis)
  echo "\n=== Brouillons ==="
  for i, d in drafts.drafts:
    echo i, ". ", d.label, " :\n", d.text, "\n"

  discard tk.addReminder("Renouveler carte d'identité", times.now() + 7.days, "admin", 4)
  echo "\nRappels actifs : ", tk.listActiveReminders().len
