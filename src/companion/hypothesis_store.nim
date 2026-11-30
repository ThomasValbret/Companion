## Hypothesis Store
## ================
## Persistance JSON des analyses d'hypothèses avec conservation du statut.

import std/[json, os, times, strutils]
import nt_certainty

type
  StoredHypothesisBundle* = object
    id*: string
    createdAt*: string
    analysis*: CertaintyAnalysis
    display*: string

proc newBundleId*(): string =
  "hyp-" & $getTime().toUnix()

proc saveAnalysis*(path: string; analysis: CertaintyAnalysis; id: string = ""): StoredHypothesisBundle =
  ## Écrit l'analyse (statuts inclus) sur disque et retourne le paquet stocké.
  result.id = if id.len > 0: id else: newBundleId()
  result.createdAt = times.now().utc().format("yyyy-MM-dd'T'HH:mm:ss'Z'")
  result.analysis = analysis
  result.display = toTable(analysis)
  var root = %*{
    "id": result.id,
    "created_at": result.createdAt,
    "analysis": analysis.toJson(),
    "display": result.display
  }
  let dir = path.parentDir
  if dir.len > 0 and not dirExists(dir):
    createDir(dir)
  writeFile(path, pretty(root))

proc loadAnalysis*(path: string): StoredHypothesisBundle =
  ## Recharge un paquet ; chaque hypothèse conserve son statut d'origine.
  if not fileExists(path):
    raise newException(IOError, "Hypothesis store introuvable: " & path)
  let root = parseFile(path)
  result.id = root{"id"}.getStr("")
  result.createdAt = root{"created_at"}.getStr("")
  result.analysis = fromJson(root{"analysis"})
  result.display = root{"display"}.getStr(toTable(result.analysis))

proc updateAndSave*(path: string; bundle: var StoredHypothesisBundle) =
  ## Réécrit le paquet après mutation de statut (affichage resynchronisé).
  bundle.display = toTable(bundle.analysis)
  var root = %*{
    "id": bundle.id,
    "created_at": bundle.createdAt,
    "analysis": bundle.analysis.toJson(),
    "display": bundle.display
  }
  writeFile(path, pretty(root))
