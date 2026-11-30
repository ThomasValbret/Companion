## Skill Parser
## ============
## Charge les skills JSON (contextes professionnels et sociaux)
## depuis le répertoire skills/json/ pour les modules companion/neuroa.

import std/[json, strutils, os, options]
export options

# ─── Types alignés sur le schéma YAML/JSON ───

type
  RiskLevel* = enum
    rlLow, rlMedium, rlHigh, rlCritical

  StructuralRule* = enum
    srFormeFonction, srProxy, srAsymetrie, srImpossibilite, srChangementCadre

  DomainInfo* = object
    id*: string
    label*: string
    characteristics*: seq[string]

  SkillPattern* = object
    id*: string
    name*: string
    description*: string
    said*: string
    done*: string
    riskLevel*: RiskLevel
    structuralRule*: StructuralRule

  SkillOption* = object
    id*: string
    label*: string
    action*: string
    risk*: int
    benefit*: string
    whenText*: string

  ContextSkill* = object
    name*: string
    description*: string
    version*: string
    domain*: DomainInfo
    patterns*: seq[SkillPattern]
    options*: seq[SkillOption]

  SkillLibrary* = ref object
    skills*: seq[ContextSkill]
    loaded*: bool

# ─── Helpers ───

proc parseRiskLevel(s: string): RiskLevel =
  case s.toLowerAscii
  of "low": rlLow
  of "medium": rlMedium
  of "high": rlHigh
  of "critical": rlCritical
  else: rlLow

proc parseStructuralRule(s: string): StructuralRule =
  case s.toLowerAscii
  of "forme_fonction": srFormeFonction
  of "proxy": srProxy
  of "asymetrie_distribution": srAsymetrie
  of "impossibilite_refutation": srImpossibilite
  of "changement_cadre": srChangementCadre
  else: srFormeFonction

proc parseDomain(node: JsonNode): DomainInfo =
  result.id = node{"id"}.getStr("")
  result.label = node{"label"}.getStr("")
  if node.hasKey("characteristics") and node{"characteristics"}.kind == JArray:
    for c in node{"characteristics"}:
      result.characteristics.add(c.getStr(""))

proc parsePattern(node: JsonNode): SkillPattern =
  result.id = node{"id"}.getStr("")
  result.name = node{"name"}.getStr("")
  result.description = node{"description"}.getStr("")
  result.said = node{"said"}.getStr("")
  result.done = node{"done"}.getStr("")
  result.riskLevel = parseRiskLevel(node{"risk_level"}.getStr("low"))
  result.structuralRule = parseStructuralRule(node{"structural_rule"}.getStr("forme_fonction"))

proc parseOption(node: JsonNode): SkillOption =
  result.id = node{"id"}.getStr("")
  result.label = node{"label"}.getStr("")
  result.action = node{"action"}.getStr("")
  result.risk = node{"risk"}.getInt(0)
  result.benefit = node{"benefit"}.getStr("")
  result.whenText = node{"when"}.getStr("")

proc parseSkill(node: JsonNode): ContextSkill =
  result.name = node{"name"}.getStr("")
  result.description = node{"description"}.getStr("")
  result.version = node{"version"}.getStr("1.0")
  if node.hasKey("domain"):
    result.domain = parseDomain(node{"domain"})
  if node.hasKey("patterns") and node{"patterns"}.kind == JArray:
    for p in node{"patterns"}:
      result.patterns.add(parsePattern(p))
  if node.hasKey("options") and node{"options"}.kind == JArray:
    for o in node{"options"}:
      result.options.add(parseOption(o))

# ─── API publique ───

proc newSkillLibrary*(): SkillLibrary =
  SkillLibrary(skills: @[], loaded: false)

proc loadSkill*(lib: SkillLibrary; path: string): bool =
  ## Charge un skill JSON depuis un chemin de fichier.
  if not fileExists(path):
    return false
  try:
    let node = parseFile(path)
    let skill = parseSkill(node)
    lib.skills.add(skill)
    lib.loaded = true
    result = true
  except:
    result = false

proc loadDirectory*(lib: SkillLibrary; dir: string): int =
  ## Charge tous les skills JSON depuis un répertoire (récursif).
  result = 0
  if not dirExists(dir):
    return 0
  for f in walkDirRec(dir):
    if f.endsWith(".json"):
      if lib.loadSkill(f):
        inc result

proc getSkill*(lib: SkillLibrary; name: string): Option[ContextSkill] =
  ## Récupère un skill par son nom.
  for s in lib.skills:
    if s.name == name:
      return some(s)

proc matchPatterns*(skill: ContextSkill; text: string): seq[SkillPattern] =
  ## Retourne les patterns dont le champ `said` ou `name` est contenu dans le texte.
  let lowerText = text.toLowerAscii
  for p in skill.patterns:
    if lowerText.contains(p.said.toLowerAscii) or lowerText.contains(p.name.toLowerAscii):
      result.add(p)

proc suggestOptions*(skill: ContextSkill; maxRisk: int = 2): seq[SkillOption] =
  ## Filtre les options selon le niveau de risque maximal accepté.
  for o in skill.options:
    if o.risk <= maxRisk:
      result.add(o)

proc listAvailableSkills*(lib: SkillLibrary): seq[string] =
  ## Liste les noms de tous les skills chargés.
  for s in lib.skills:
    result.add(s.name)

# ─── Chargement par défaut ───

proc loadDefaultSkills*(lib: SkillLibrary; baseDir: string = "") =
  ## Charge les skills par défaut depuis skills/json.
  let dir = if baseDir.len > 0: baseDir
            else: currentSourcePath.parentDir / "skills" / "json"
  discard lib.loadDirectory(dir)
