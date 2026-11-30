## Journal Manager — SQLite + JSON Fallback
## ===========================================
## Carnet de bord structuré pour suivi personnel/professionnel.
## Stockage SQLite local avec fallback JSON si sqlite indisponible.
## Compilez avec -d:withSqlite pour activer SQLite (nécessite sqlite3).

import std/[json, strutils, tables, times, sequtils, algorithm, os]

when defined(withSqlite):
  import std/db_sqlite

# ─── Types ───

type
  JournalEntryType* = enum
    jetObservation    ## Observation factuelle
    jetInteraction    ## Interaction sociale/professionnelle
    jetDecision       ## Décision prise
    jetReflection     ## Réflexion post-hoc
    jetMilestone      ## Événement marquant

  JournalEntry* = object
    id*: int64
    entryType*: JournalEntryType
    date*: DateTime
    category*: string
    title*: string
    content*: string
    tags*: seq[string]
    relatedEntryIds*: seq[int64]
    mood*: int
    energy*: int
    metadata*: JsonNode

  JournalFilter* = object
    entryTypes*: set[JournalEntryType]
    categories*: seq[string]
    tags*: seq[string]
    dateFrom*: DateTime
    dateTo*: DateTime
    moodMin*: int
    moodMax*: int
    searchQuery*: string

  JournalStats* = object
    totalEntries*: int
    entriesByType*: Table[JournalEntryType, int]
    entriesByCategory*: Table[string, int]
    averageMood*: float
    averageEnergy*: float
    mostFrequentTags*: seq[tuple[tag: string, count: int]]
    streakDays*: int

  JournalManager* = ref object
    dbPath*: string
    useJsonFallback*: bool
    jsonEntries*: seq[JournalEntry]
    jsonPath*: string
    when defined(withSqlite):
      db*: DbConn

# ─── Helpers ───

proc tagsToString(tags: seq[string]): string = tags.join(",")
proc tagsFromString(s: string): seq[string] =
  if s.len == 0: return @[]
  result = s.split(",")

proc relatedIdsToString(ids: seq[int64]): string =
  var parts: seq[string] = @[]
  for id in ids: parts.add($id)
  result = parts.join(",")

proc relatedIdsFromString(s: string): seq[int64] =
  if s.len == 0: return @[]
  for part in s.split(","):
    try: result.add(parseBiggestInt(part))
    except: discard

proc entryTypeToString(t: JournalEntryType): string =
  case t:
  of jetObservation: "observation"
  of jetInteraction: "interaction"
  of jetDecision: "decision"
  of jetReflection: "reflection"
  of jetMilestone: "milestone"

proc entryTypeFromString(s: string): JournalEntryType =
  case s:
  of "interaction": jetInteraction
  of "decision": jetDecision
  of "reflection": jetReflection
  of "milestone": jetMilestone
  else: jetObservation

when defined(withSqlite):
  proc rowToEntry(row: Row): JournalEntry =
    result.id = parseBiggestInt(row[0])
    result.entryType = entryTypeFromString(row[1])
    result.date = parse(row[2], "yyyy-MM-dd HH:mm:ss")
    result.category = row[3]
    result.title = row[4]
    result.content = row[5]
    result.tags = tagsFromString(row[6])
    result.relatedEntryIds = relatedIdsFromString(row[7])
    result.mood = parseInt(row[8])
    result.energy = parseInt(row[9])
    try: result.metadata = parseJson(row[10])
    except: result.metadata = newJObject()

# ─── Construction ───

proc newJournalManager*(dbPath: string = "journal.db"): JournalManager =
  let useJson = not defined(withSqlite)
  result = JournalManager(
    dbPath: dbPath,
    useJsonFallback: useJson,
    jsonEntries: @[],
    jsonPath: dbPath.changeFileExt("json")
  )

  when defined(withSqlite):
    try:
      result.db = open(dbPath, "", "", "")
      result.db.exec("""
        CREATE TABLE IF NOT EXISTS journal_entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entry_type TEXT NOT NULL, date TEXT NOT NULL,
          category TEXT NOT NULL, title TEXT NOT NULL, content TEXT NOT NULL,
          tags TEXT, related_ids TEXT, mood INTEGER DEFAULT 0,
          energy INTEGER DEFAULT 0, metadata TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_journal_date ON journal_entries(date);
        CREATE INDEX IF NOT EXISTS idx_journal_category ON journal_entries(category);
        CREATE INDEX IF NOT EXISTS idx_journal_type ON journal_entries(entry_type);
      """)
    except:
      result.useJsonFallback = true
      result.db = nil

  if result.useJsonFallback and fileExists(result.jsonPath):
    try:
      let data = parseFile(result.jsonPath)
      if data.kind == JArray:
        for item in data:
          var entry = JournalEntry(
            id: item{"id"}.getBiggestInt(0),
            entryType: entryTypeFromString(item{"entryType"}.getStr("observation")),
            date: parse(item{"date"}.getStr(""), "yyyy-MM-dd HH:mm:ss"),
            category: item{"category"}.getStr(""),
            title: item{"title"}.getStr(""),
            content: item{"content"}.getStr(""),
            mood: item{"mood"}.getInt(0),
            energy: item{"energy"}.getInt(0),
            metadata: item{"metadata"}
          )
          if item.hasKey("tags") and item{"tags"}.kind == JArray:
            for t in item{"tags"}: entry.tags.add(t.getStr(""))
          if item.hasKey("relatedEntryIds") and item{"relatedEntryIds"}.kind == JArray:
            for r in item{"relatedEntryIds"}: entry.relatedEntryIds.add(r.getBiggestInt(0))
          result.jsonEntries.add(entry)
    except:
      discard

# ─── Fallback JSON persistence ───

proc saveJsonFallback(jm: JournalManager) =
  var arr = newJArray()
  for e in jm.jsonEntries:
    arr.add(%*{
      "id": e.id, "entryType": entryTypeToString(e.entryType),
      "date": e.date.format("yyyy-MM-dd HH:mm:ss"),
      "category": e.category, "title": e.title, "content": e.content,
      "tags": e.tags, "relatedEntryIds": e.relatedEntryIds,
      "mood": e.mood, "energy": e.energy, "metadata": e.metadata
    })
  writeFile(jm.jsonPath, pretty(arr))

# ─── CRUD ───

proc addEntry*(jm: JournalManager; entry: var JournalEntry): int64 =
  entry.id = getTime().toUnix()
  entry.date = now()

  if jm.useJsonFallback:
    jm.jsonEntries.add(entry)
    jm.saveJsonFallback()
    result = entry.id
  else:
    when defined(withSqlite):
      try:
        let sql = """
          INSERT INTO journal_entries
          (entry_type, date, category, title, content, tags, related_ids, mood, energy, metadata)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """
        jm.db.exec(sql, entryTypeToString(entry.entryType),
          entry.date.format("yyyy-MM-dd HH:mm:ss"), entry.category,
          entry.title, entry.content, tagsToString(entry.tags),
          relatedIdsToString(entry.relatedEntryIds), $entry.mood,
          $entry.energy, $entry.metadata)
        result = jm.db.lastInsertRowId()
        entry.id = result
      except:
        result = entry.id
    else:
      result = entry.id

proc getEntry*(jm: JournalManager; id: int64): JournalEntry =
  if jm.useJsonFallback:
    for e in jm.jsonEntries:
      if e.id == id: return e
  else:
    when defined(withSqlite):
      try:
        let row = jm.db.getRow("SELECT * FROM journal_entries WHERE id = ?", $id)
        if row[0].len > 0: return rowToEntry(row)
      except: discard
  result = JournalEntry()

proc updateEntry*(jm: JournalManager; entry: JournalEntry) =
  if jm.useJsonFallback:
    for i, e in jm.jsonEntries:
      if e.id == entry.id:
        jm.jsonEntries[i] = entry
        jm.saveJsonFallback()
        break
  else:
    when defined(withSqlite):
      try:
        let sql = """
          UPDATE journal_entries SET entry_type = ?, date = ?, category = ?,
          title = ?, content = ?, tags = ?, related_ids = ?, mood = ?,
          energy = ?, metadata = ? WHERE id = ?
        """
        jm.db.exec(sql, entryTypeToString(entry.entryType),
          entry.date.format("yyyy-MM-dd HH:mm:ss"), entry.category,
          entry.title, entry.content, tagsToString(entry.tags),
          relatedIdsToString(entry.relatedEntryIds), $entry.mood,
          $entry.energy, $entry.metadata, $entry.id)
      except: discard

proc deleteEntry*(jm: JournalManager; id: int64) =
  if jm.useJsonFallback:
    jm.jsonEntries = jm.jsonEntries.filterIt(it.id != id)
    jm.saveJsonFallback()
  else:
    when defined(withSqlite):
      try: jm.db.exec("DELETE FROM journal_entries WHERE id = ?", $id)
      except: discard

# ─── Recherche ───

proc search*(jm: JournalManager; filter: JournalFilter): seq[JournalEntry] =
  var results: seq[JournalEntry] = @[]

  if jm.useJsonFallback:
    for e in jm.jsonEntries:
      if filter.entryTypes.len > 0 and e.entryType notin filter.entryTypes: continue
      if filter.categories.len > 0 and e.category notin filter.categories: continue
      if filter.tags.len > 0:
        var hasTag = false
        for t in filter.tags:
          if t in e.tags: hasTag = true; break
        if not hasTag: continue
      if filter.dateFrom != default(DateTime) and e.date < filter.dateFrom: continue
      if filter.dateTo != default(DateTime) and e.date > filter.dateTo: continue
      if filter.moodMin != 0 and e.mood < filter.moodMin: continue
      if filter.moodMax != 0 and e.mood > filter.moodMax: continue
      if filter.searchQuery.len > 0:
        let q = filter.searchQuery.toLowerAscii()
        if q notin e.title.toLowerAscii() and q notin e.content.toLowerAscii(): continue
      results.add(e)
    results.sort(proc(a, b: JournalEntry): int = cmp(b.date, a.date))
  else:
    when defined(withSqlite):
      try:
        var sql = "SELECT * FROM journal_entries WHERE 1=1"
        var params: seq[string] = @[]
        if filter.categories.len > 0:
          sql.add(" AND category IN (")
          for i, c in filter.categories:
            if i > 0: sql.add(",")
            sql.add("?")
            params.add(c)
          sql.add(")")
        if filter.moodMin != 0:
          sql.add(" AND mood >= ?"); params.add($filter.moodMin)
        if filter.moodMax != 0:
          sql.add(" AND mood <= ?"); params.add($filter.moodMax)
        if filter.searchQuery.len > 0:
          sql.add(" AND (title LIKE ? OR content LIKE ?)")
          let q = "%" & filter.searchQuery & "%"
          params.add(q); params.add(q)
        sql.add(" ORDER BY date DESC")
        for row in jm.db.fastRows(sql, params):
          results.add(rowToEntry(row))
      except: discard

  result = results

# ─── Statistiques ───

proc getStats*(jm: JournalManager; days: int = 30): JournalStats =
  let cutoff = now() - days.days
  var entries: seq[JournalEntry]

  if jm.useJsonFallback:
    entries = jm.jsonEntries.filterIt(it.date >= cutoff)
  else:
    when defined(withSqlite):
      try:
        let sql = "SELECT * FROM journal_entries WHERE date >= ? ORDER BY date"
        let cutoffStr = cutoff.format("yyyy-MM-dd HH:mm:ss")
        for row in jm.db.fastRows(sql, cutoffStr):
          entries.add(rowToEntry(row))
      except: discard

  result.totalEntries = entries.len
  for e in entries:
    if result.entriesByType.hasKey(e.entryType): result.entriesByType[e.entryType] += 1
    else: result.entriesByType[e.entryType] = 1
    if result.entriesByCategory.hasKey(e.category): result.entriesByCategory[e.category] += 1
    else: result.entriesByCategory[e.category] = 1
    result.averageMood += float(e.mood)
    result.averageEnergy += float(e.energy)

  if entries.len > 0:
    result.averageMood /= float(entries.len)
    result.averageEnergy /= float(entries.len)

  var sortedDates = entries.mapIt(it.date)
  sortedDates.sort()
  sortedDates = sortedDates.deduplicate()
  var currentStreak = 0
  var maxStreak = 0
  var lastDate = default(DateTime)
  for d in sortedDates:
    if lastDate == default(DateTime) or (d - lastDate).inDays <= 1:
      currentStreak += 1
    else:
      currentStreak = 1
    maxStreak = max(maxStreak, currentStreak)
    lastDate = d
  result.streakDays = maxStreak

  var tagCounts = initTable[string, int]()
  for e in entries:
    for t in e.tags:
      if tagCounts.hasKey(t): tagCounts[t] += 1
      else: tagCounts[t] = 1
  var tagList: seq[tuple[tag: string, count: int]] = @[]
  for t, c in tagCounts: tagList.add((t, c))
  tagList.sort(proc(a, b: auto): int = cmp(b.count, a.count))
  result.mostFrequentTags = tagList[0 ..< min(10, tagList.len)]

# ─── Templates ───

proc createInteractionEntry*(jm: JournalManager; category, title, whatHappened,
    myReading, myAction: string; outcome: string = ""; mood: int = 0;
    energy: int = 3; tags: seq[string] = @[]): int64 =
  var entry = JournalEntry(
    entryType: jetInteraction, category: category, title: title,
    content: "Ce qui s'est passé : " & whatHappened & "\n\n" &
             "Ma lecture : " & myReading & "\n\n" &
             "Mon action : " & myAction &
             (if outcome.len > 0: "\n\nRésultat : " & outcome else: ""),
    tags: tags, mood: mood, energy: energy, metadata: %*{})
  result = jm.addEntry(entry)

proc createObservationEntry*(jm: JournalManager; category, title, facts: string;
    tags: seq[string] = @[]): int64 =
  var entry = JournalEntry(
    entryType: jetObservation, category: category, title: title,
    content: "Faits observés : " & facts, tags: tags, metadata: %*{})
  result = jm.addEntry(entry)

proc createReflectionEntry*(jm: JournalManager; category, title, context,
    whatIDid, whatWorked, whatDidnt, nextTime: string; tags: seq[string] = @[]): int64 =
  var entry = JournalEntry(
    entryType: jetReflection, category: category, title: title,
    content: "Contexte : " & context & "\n\n" &
             "Ce que j'ai fait : " & whatIDid & "\n\n" &
             "Ce qui a fonctionné : " & whatWorked & "\n\n" &
             "Ce qui n'a pas fonctionné : " & whatDidnt & "\n\n" &
             "La prochaine fois : " & nextTime,
    tags: tags, metadata: %*{})
  result = jm.addEntry(entry)

# ─── Export ───

proc exportToJson*(jm: JournalManager; path: string) =
  var arr = newJArray()
  let entries = if jm.useJsonFallback: jm.jsonEntries else: @[]
  for e in entries:
    arr.add(%*{
      "id": e.id, "entryType": entryTypeToString(e.entryType),
      "date": e.date.format("yyyy-MM-dd HH:mm:ss"),
      "category": e.category, "title": e.title, "content": e.content,
      "tags": e.tags, "mood": e.mood, "energy": e.energy
    })
  writeFile(path, pretty(arr))

# ─── Tests ───

when isMainModule:
  let jm = newJournalManager("test_journal")
  discard jm.createObservationEntry("travail", "Arrivée", "Arrivée à 8h15", @["ponctualité"])
  discard jm.createInteractionEntry("travail", "Réunion", "Réunion d'équipe",
    "Le chef a semblé distrait", "J'ai présenté mon protocole", "Protocole accepté",
    mood = 1, energy = 4, tags = @["réunion"])
  let stats = jm.getStats(30)
  echo "Entrées : ", stats.totalEntries
  echo "Humeur moyenne : ", stats.averageMood
  echo "Série : ", stats.streakDays, " jours"
