## Companion Tools — consommateur NimAgentLibrary
## ==============================================
## Enregistre des outils SDK (`Tool` / `Future[string]`) autour du domaine Companion.

import std/[json, strutils, times, tables]
import nimagent/tools/registry
import nimagent/tools/permissions
import nimagent/utils/async_compat
import nimagent/utils/json_compat
import ../[communication_analyzer, draft_assistant, journal_manager, companion]

var companionSession*: CompanionSession
var companionToolkit*: CompanionToolkit
var companionInit* = false

proc ensureCompanionInit() =
  if not companionInit:
    companionSession = newCompanionSession()
    companionToolkit = newCompanionToolkit()
    companionInit = true

proc errJson(msg: string): string =
  pretty(%*{"error": msg})

proc okJson(id: int64, status: string): string =
  pretty(%*{"id": id, "status": status})

proc objectSchema(props: JsonNode; required: seq[string] = @[]): JsonNode =
  result = %*{
    "type": "object",
    "properties": props,
    "additionalProperties": false
  }
  if required.len > 0:
    var req = newJArray()
    for r in required: req.add(%r)
    result["required"] = req

proc registerCompanionTools*(reg: ToolRegistry) =
  ensureCompanionInit()

  proc analyzeCommunication(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let text = args{"text"}.getStr("")
    if text.len == 0: return errJson("Champ 'text' requis")
    return analyzeText(text).toJson().pretty

  proc generateDrafts(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let text = args{"text"}.getStr("")
    let intent = args{"intent"}.getStr("")
    let toneStr = args{"tone"}.getStr("neutral")
    if text.len == 0: return errJson("Champ 'text' requis")
    var tone = dtNeutral
    case toneStr.toLowerAscii()
    of "formal": tone = dtFormal
    of "warm": tone = dtWarm
    of "minimal": tone = dtMinimal
    of "structured": tone = dtStructured
    else: tone = dtNeutral
    return companionSession.analyzeAndDraft(text, intent, tone).toJson().pretty

  proc addJournalEntry(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let entryType = args{"entry_type"}.getStr("observation")
    let category = args{"category"}.getStr("general")
    let title = args{"title"}.getStr("")
    let content = args{"content"}.getStr("")
    if title.len == 0: return errJson("Champ 'title' requis")
    var entry = JournalEntry(
      entryType: jetObservation,
      category: category,
      title: title,
      content: content,
      tags: @[],
      metadata: %*{}
    )
    case entryType.toLowerAscii()
    of "interaction": entry.entryType = jetInteraction
    of "decision": entry.entryType = jetDecision
    of "reflection": entry.entryType = jetReflection
    of "milestone": entry.entryType = jetMilestone
    else: discard
    if args.hasKey("tags") and args{"tags"}.kind == JArray:
      for t in args{"tags"}: entry.tags.add(t.getStr(""))
    if args.hasKey("mood"): entry.mood = args{"mood"}.getInt(0)
    if args.hasKey("energy"): entry.energy = args{"energy"}.getInt(3)
    let id = companionSession.journal.addEntry(entry)
    return okJson(id, "created")

  proc getJournalStats(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let days = args{"days"}.getInt(7)
    let stats = companionSession.journal.getStats(days)
    var byType = newJObject()
    for t, c in stats.entriesByType: byType[$t] = %c
    var byCategory = newJObject()
    for c, n in pairs(stats.entriesByCategory): byCategory[c] = %n
    var tagsArr = newJArray()
    for t in stats.mostFrequentTags:
      tagsArr.add(%*{"tag": t.tag, "count": t.count})
    return pretty(%*{
      "total_entries": stats.totalEntries,
      "average_mood": stats.averageMood,
      "average_energy": stats.averageEnergy,
      "streak_days": stats.streakDays,
      "by_type": byType,
      "by_category": byCategory,
      "top_tags": tagsArr
    })

  proc searchJournal(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    var filter = JournalFilter()
    if args.hasKey("categories") and args{"categories"}.kind == JArray:
      for c in args{"categories"}: filter.categories.add(c.getStr(""))
    if args.hasKey("tags") and args{"tags"}.kind == JArray:
      for t in args{"tags"}: filter.tags.add(t.getStr(""))
    if args.hasKey("query"): filter.searchQuery = args{"query"}.getStr("")
    let entries = companionSession.journal.search(filter)
    var arr = newJArray()
    for e in entries:
      arr.add(%*{
        "id": e.id, "type": $e.entryType,
        "date": e.date.format("yyyy-MM-dd HH:mm:ss"),
        "category": e.category, "title": e.title, "content": e.content,
        "tags": e.tags, "mood": e.mood, "energy": e.energy
      })
    return pretty(%*{"entries": arr, "count": arr.len})

  proc addReminder(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let title = args{"title"}.getStr("")
    let dueStr = args{"due_at"}.getStr("")
    let category = args{"category"}.getStr("general")
    let priority = args{"priority"}.getInt(3)
    if title.len == 0 or dueStr.len == 0:
      return errJson("Champs 'title' et 'due_at' requis (format yyyy-MM-dd HH:mm)")
    let dueAt = parse(dueStr, "yyyy-MM-dd HH:mm")
    let id = companionToolkit.addReminder(title, dueAt, category, priority)
    return okJson(id, "reminder_created")

  proc listReminders(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let active = companionToolkit.listActiveReminders()
    var arr = newJArray()
    for r in active:
      arr.add(%*{
        "id": r.id, "title": r.title,
        "due_at": r.dueAt.format("yyyy-MM-dd HH:mm:ss"),
        "category": r.category, "priority": r.priority, "done": r.done
      })
    return pretty(%*{"reminders": arr, "count": arr.len})

  proc analyzeWithContext(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let text = args{"text"}.getStr("")
    let context = args{"context"}.getStr("")
    let maxRisk = args{"max_risk"}.getInt(2)
    if text.len == 0: return errJson("Champ 'text' requis")
    if context.len == 0: return errJson("Champ 'context' requis")
    return companionSession.analyzeWithContext(text, context, maxRisk).toJson().pretty

  proc listContexts(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let contexts = companionToolkit.listAvailableContexts()
    var arr = newJArray()
    for c in contexts: arr.add(%c)
    return pretty(%*{"contexts": arr, "count": arr.len})

  proc getSkillOptions(args: JsonNode): Future[string] {.async.} =
    ensureCompanionInit()
    let context = args{"context"}.getStr("")
    let maxRisk = args{"max_risk"}.getInt(2)
    if context.len == 0: return errJson("Champ 'context' requis")
    let options = companionToolkit.getSkillOptions(context, maxRisk)
    var arr = newJArray()
    for o in options:
      arr.add(%*{
        "id": o.id, "label": o.label, "action": o.action,
        "risk": o.risk, "benefit": o.benefit, "when": o.whenText
      })
    return pretty(%*{"options": arr, "count": arr.len})

  reg.register(Tool(
    name: "analyze_communication",
    description: "Analyse un texte pour détecter les patterns de communication",
    schema: objectSchema(%*{"text": %*{"type": "string", "description": "Texte à analyser"}}, @["text"]),
    permissions: defaultSafePermissions(),
    action: analyzeCommunication
  ))
  reg.register(Tool(
    name: "generate_drafts",
    description: "Génère plusieurs brouillons de réponse à un message reçu",
    schema: objectSchema(%*{
      "text": %*{"type": "string"},
      "intent": %*{"type": "string"},
      "tone": %*{"type": "string", "description": "formal|neutral|warm|minimal|structured"}
    }, @["text"]),
    permissions: defaultSafePermissions(),
    action: generateDrafts
  ))
  reg.register(Tool(
    name: "add_journal_entry",
    description: "Ajoute une entrée au journal structuré",
    schema: objectSchema(%*{
      "entry_type": %*{"type": "string"},
      "category": %*{"type": "string"},
      "title": %*{"type": "string"},
      "content": %*{"type": "string"},
      "tags": %*{"type": "array", "items": %*{"type": "string"}},
      "mood": %*{"type": "integer"},
      "energy": %*{"type": "integer"}
    }, @["title"]),
    permissions: defaultWritePermissions(),
    action: addJournalEntry
  ))
  reg.register(Tool(
    name: "get_journal_stats",
    description: "Statistiques du journal sur N jours",
    schema: objectSchema(%*{"days": %*{"type": "integer", "default": 7}}),
    permissions: defaultSafePermissions(),
    action: getJournalStats
  ))
  reg.register(Tool(
    name: "search_journal",
    description: "Recherche dans le journal avec filtres",
    schema: objectSchema(%*{
      "categories": %*{"type": "array", "items": %*{"type": "string"}},
      "tags": %*{"type": "array", "items": %*{"type": "string"}},
      "query": %*{"type": "string"}
    }),
    permissions: defaultSafePermissions(),
    action: searchJournal
  ))
  reg.register(Tool(
    name: "add_reminder",
    description: "Ajoute un rappel avec date et priorité",
    schema: objectSchema(%*{
      "title": %*{"type": "string"},
      "due_at": %*{"type": "string", "description": "yyyy-MM-dd HH:mm"},
      "category": %*{"type": "string"},
      "priority": %*{"type": "integer"}
    }, @["title", "due_at"]),
    permissions: defaultWritePermissions(),
    action: addReminder
  ))
  reg.register(Tool(
    name: "list_reminders",
    description: "Liste les rappels actifs",
    schema: objectSchema(%*{}),
    permissions: defaultSafePermissions(),
    action: listReminders
  ))
  reg.register(Tool(
    name: "analyze_with_context",
    description: "Analyse un texte avec un contexte professionnel ou social",
    schema: objectSchema(%*{
      "text": %*{"type": "string"},
      "context": %*{"type": "string"},
      "max_risk": %*{"type": "integer"}
    }, @["text", "context"]),
    permissions: defaultSafePermissions(),
    action: analyzeWithContext
  ))
  reg.register(Tool(
    name: "list_contexts",
    description: "Liste tous les contextes (skills) disponibles",
    schema: objectSchema(%*{}),
    permissions: defaultSafePermissions(),
    action: listContexts
  ))
  reg.register(Tool(
    name: "get_skill_options",
    description: "Retourne les options suggérées pour un contexte donné",
    schema: objectSchema(%*{
      "context": %*{"type": "string"},
      "max_risk": %*{"type": "integer"}
    }, @["context"]),
    permissions: defaultSafePermissions(),
    action: getSkillOptions
  ))
