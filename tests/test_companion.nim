## test_companion.nim — suites portées depuis nimagent_origine

import std/[os, json, strutils, unittest]
import companion/skill_parser
import companion/communication_analyzer

const SKILL_JSON_VALID = """
{
  "name": "TestSkill",
  "description": "Un skill de test",
  "version": "1.0",
  "domain": {
    "id": "test_domain",
    "label": "Domaine de test",
    "characteristics": ["rapide", "simple", "unitaire"]
  },
  "patterns": [
    {
      "id": "p1",
      "name": "PatternDirect",
      "description": "Un pattern direct",
      "said": "je veux",
      "done": "Demande formulée directement",
      "risk_level": "low",
      "structural_rule": "forme_fonction"
    },
    {
      "id": "p2",
      "name": "PatternProxy",
      "description": "Un pattern proxy",
      "said": "on pourrait peut-être",
      "done": "Demande déguisée",
      "risk_level": "medium",
      "structural_rule": "proxy"
    }
  ],
  "options": [
    {
      "id": "o1",
      "label": "OptionFaible",
      "action": "Reformuler directement",
      "risk": 1,
      "benefit": "Clarté maximale",
      "when": "Texte ambigu détecté"
    },
    {
      "id": "o2",
      "label": "OptionMoyenne",
      "action": "Demander confirmation",
      "risk": 2,
      "benefit": "Vérification du consentement",
      "when": "Incertitude élevée"
    },
    {
      "id": "o3",
      "label": "OptionHaute",
      "action": "Escalader au responsable",
      "risk": 3,
      "benefit": "Sécurité maximale",
      "when": "Pattern à haut risque"
    }
  ]
}
"""

const SKILL_JSON_INVALID = """{ "broken": true, "name": }"""

proc writeTemp(content: string): string =
  let path = getTempDir() / "companion_test_skill.json"
  try: writeFile(path, content)
  except IOError: discard
  result = path

suite "SkillParser — chargement et parsing":

  setup:
    let lib = newSkillLibrary()

  test "SkillLibrary est vide à l'initialisation":
    check lib.skills.len == 0

  test "loadSkill charge un JSON valide":
    let path = writeTemp(SKILL_JSON_VALID)
    let ok = lib.loadSkill(path)
    check ok
    check lib.skills.len == 1
    check lib.skills[0].name == "TestSkill"
    check lib.skills[0].patterns.len == 2
    check lib.skills[0].options.len == 3

  test "loadSkill refuse un JSON invalide":
    let path = getTempDir() / "companion_test_skill_bad.json"
    try: writeFile(path, SKILL_JSON_INVALID)
    except IOError: discard
    let ok = lib.loadSkill(path)
    check not ok
    check lib.skills.len == 0

  test "getSkill retrouve par nom":
    discard lib.loadSkill(writeTemp(SKILL_JSON_VALID))
    let opt = lib.getSkill("TestSkill")
    check opt.isSome
    check opt.get().domain.id == "test_domain"

  test "suggestOptions respecte maxRisk":
    discard lib.loadSkill(writeTemp(SKILL_JSON_VALID))
    let skill = lib.skills[0]
    let opts = skill.suggestOptions(2)
    check opts.len == 2
    for o in opts:
      check o.risk <= 2

suite "CommunicationAnalyzer":

  test "analyse texte direct":
    let analysis = analyzeText("Je veux cette information maintenant.")
    check analysis.directnessScore >= 0.0
    check analysis.ambiguityScore >= 0.0

  test "analyse texte vide — pas de crash":
    let analysis = analyzeText("")
    check analysis.directnessScore >= 0.0
    check analysis.suggestions.len >= 1

  test "toJson produit un objet":
    let analysis = analyzeText("je veux un rapport")
    let j = analysis.toJson()
    check j.kind == JObject

  test "analyzeWithSkill combine skill et heuristiques":
    let path = writeTemp(SKILL_JSON_VALID)
    let lib = newSkillLibrary()
    discard lib.loadSkill(path)
    let skill = lib.skills[0]
    let ctx = analyzeWithSkill("je veux un rapport", skill, maxRisk = 2)
    check ctx.skillOptions.len <= 2
    let j = ctx.toJson()
    check j.hasKey("baseAnalysis")

suite "Companion — robustesse":

  test "chargement répertoire inexistant":
    let lib = newSkillLibrary()
    check lib.loadDirectory("/chemin/inexistant/du/tout") == 0

  test "plusieurs skills":
    let lib = newSkillLibrary()
    let path1 = getTempDir() / "companion_skill_a.json"
    let path2 = getTempDir() / "companion_skill_b.json"
    var s2 = SKILL_JSON_VALID.replace("\"TestSkill\"", "\"TestSkill2\"")
    try:
      writeFile(path1, SKILL_JSON_VALID)
      writeFile(path2, s2)
    except IOError: discard
    discard lib.loadSkill(path1)
    discard lib.loadSkill(path2)
    let names = lib.listAvailableSkills()
    check names.len == 2
    check "TestSkill" in names
    check "TestSkill2" in names
