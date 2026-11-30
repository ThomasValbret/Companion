## Literal Decoder
## ===============
## Décodeur littéral : ce qui est dit vs ce qui est fait concrètement.
## Charge ses patterns depuis un skill JSON.

import std/[json, strutils, tables, sequtils, os]

# ─── Types ───

type
  LiteralPattern* = object
    id*: string
    label*: string
    category*: string
    description*: string
    saidTemplate*: string
    doneTemplate*: string
    weight*: float

  DecodedRow* = object
    element*: string
    said*: string
    done*: string
    matchedPatternId*: string

  LiteralDecodeResult* = object
    sourceText*: string
    rows*: seq[DecodedRow]
    summary*: string

  LiteralDecoder* = ref object
    patterns*: seq[LiteralPattern]
    loaded*: bool

# ─── Chargement ───

proc loadLiteralPatterns*(decoder: LiteralDecoder; path: string = "") =
  ## Charge les patterns depuis le skill JSON.
  let skillPath = if path.len > 0: path
                  else: currentSourcePath.parentDir / "skills" / "literal_patterns.json"
  if not fileExists(skillPath):
    decoder.loaded = false
    return

  try:
    let data = parseFile(skillPath)
    if data.hasKey("patterns") and data{"patterns"}.kind == JArray:
      for p in data{"patterns"}:
        decoder.patterns.add(LiteralPattern(
          id: p{"id"}.getStr(""),
          label: p{"label"}.getStr(""),
          category: p{"category"}.getStr(""),
          description: p{"description"}.getStr(""),
          saidTemplate: p{"said_template"}.getStr(""),
          doneTemplate: p{"done_template"}.getStr(""),
          weight: p{"weight"}.getFloat(1.0)
        ))
    decoder.loaded = true
  except:
    decoder.loaded = false

proc newLiteralDecoder*(skillPath: string = ""): LiteralDecoder =
  result = LiteralDecoder(patterns: @[], loaded: false)
  result.loadLiteralPatterns(skillPath)

# ─── Décodage ───

proc decode*(decoder: LiteralDecoder; text: string): LiteralDecodeResult =
  ## Analyse le texte et génère le tableau décodé.
  result.sourceText = text
  let t = text.toLowerAscii()

  for p in decoder.patterns:
    var row = DecodedRow(
      element: p.label,
      said: p.saidTemplate,
      done: p.doneTemplate,
      matchedPatternId: p.id
    )

    # Heuristique simple : si le texte contient des mots-clés du pattern
    var matched = false
    case p.id:
      of "destinataires":
        matched = t.find("cher collègue") >= 0 or t.find("monsieur") >= 0 or t.find("madame") >= 0
      of "precedent_medical":
        matched = t.find("difficultés") >= 0 or t.find("recommandations") >= 0 or t.find("antécédents") >= 0
      of "mesures_restrictives":
        matched = t.find("seul dossier") >= 0 or t.find("supervision") >= 0 or t.find("accompagnement") >= 0
      of "temporalite_floue":
        matched = t.find("ferons le point") >= 0 or t.find("en fin de semaine") >= 0 or t.find("on verra") >= 0
      of "politesse_instrumentale":
        matched = t.find("remercie") >= 0 and t.find("consignes") >= 0
      of "bienveillance_administrative":
        matched = t.find("accompagnement") >= 0 or t.find("personnalisé") >= 0
      of "autonomie_reduite":
        matched = t.find("première semaine") >= 0 or t.find("dans un premier temps") >= 0
      of "reference_autorite":
        matched = t.find("compte tenu") >= 0 or t.find("conformément") >= 0 or t.find("recommandation") >= 0
      else:
        discard

    if matched:
      # Extraction contextuelle (simplifiée)
      # On essaie de remplacer les templates par du contenu extrait du texte
      result.rows.add(row)

  if result.rows.len == 0:
    result.summary = "Aucun pattern institutionnel détecté. Le texte semble relativement direct."
  else:
    result.summary = $result.rows.len & " pattern(s) institutionnel(s) détecté(s)."

# ─── Formattage ───

proc toTable*(decodeResult: LiteralDecodeResult): string =
  ## Formate le résultat en tableau markdown.
  var res = "## Décodeur Littéral\n\n"
  res &= "| Élément | Ce qui est dit | Ce qui est fait concrètement |\n"
  res &= "|---------|---------------|------------------------------|\n"
  for r in decodeResult.rows:
    res &= "| " & r.element & " | " & r.said & " | " & r.done & " |\n"
  res &= "\n**Résumé** : " & decodeResult.summary & "\n"
  return res

proc toJson*(decodeResult: LiteralDecodeResult): JsonNode =
  var rowsArr = newJArray()
  for r in decodeResult.rows:
    rowsArr.add(%*{
      "element": %r.element,
      "said": %r.said,
      "done": %r.done,
      "pattern_id": %r.matchedPatternId
    })
  var res = newJObject()
  res["source_text"] = %decodeResult.sourceText
  res["rows"] = rowsArr
  res["summary"] = %decodeResult.summary
  res["count"] = %decodeResult.rows.len
  return res

# ─── Tests rapides ───

when isMainModule:
  let decoder = newLiteralDecoder()
  let sample = """Cher collègue,
Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
Bien à vous."""

  let res = decoder.decode(sample)
  echo toTable(res)
