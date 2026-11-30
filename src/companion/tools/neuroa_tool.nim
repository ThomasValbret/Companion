## NeuroA Tools — consommateur NimAgentLibrary
## ===========================================

import std/[json, strutils]
import nimagent/tools/registry
import nimagent/tools/permissions
import nimagent/utils/async_compat
import nimagent/utils/json_compat
import ../[literal_decoder, nt_certainty, reception_reader, option_synthesizer, neuroa, pipeline, hypothesis_store]

var neuroaSession*: NeuroASession
var neuroaInit* = false

proc ensureNeuroaInit() =
  if not neuroaInit:
    neuroaSession = newNeuroASession()
    neuroaInit = true

proc errJson(msg: string): string =
  pretty(%*{"error": msg})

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

proc registerNeuroaTools*(reg: ToolRegistry) =
  ensureNeuroaInit()

  proc decodeLiteral(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let text = args{"text"}.getStr("")
    if text.len == 0: return errJson("Champ 'text' requis")
    return neuroaSession.decodeLiteral(text).toJson().pretty

  proc evaluateHypotheses(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let text = args{"text"}.getStr("")
    if text.len == 0: return errJson("Champ 'text' requis")
    var cert = neuroaSession.evaluateHypotheses(text)
    if args{"retain_dominant"}.getBool(false):
      cert.retainDominant()
    return cert.toJson().pretty

  proc readReception(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let text = args{"text"}.getStr("")
    if text.len == 0: return errJson("Champ 'text' requis")
    return neuroaSession.readReception(text).toJson().pretty

  proc synthesizeOptions(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let context = args{"context"}.getStr("")
    if context.len == 0: return errJson("Champ 'context' requis")
    return neuroaSession.getOptions(context).toJson().pretty

  proc neuroaPipeline(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let receivedText = args{"received_text"}.getStr("")
    let ownText = args{"own_text"}.getStr("")
    let userIntent = args{"user_intent"}.getStr("")
    if receivedText.len == 0: return errJson("Champ 'received_text' requis")
    return neuroaSession.fullPipeline(receivedText, ownText, userIntent).pretty

  proc entryPipeline(args: JsonNode): Future[string] {.async.} =
    let receivedText = args{"received_text"}.getStr("")
    let userIntent = args{"user_intent"}.getStr("")
    let storePath = args{"store_path"}.getStr("")
    if receivedText.len == 0: return errJson("Champ 'received_text' requis")
    let pipe = runEntryPipeline(receivedText, userIntent, storePath)
    return pipe.toJson().pretty

  proc setHypothesisStatusTool(args: JsonNode): Future[string] {.async.} =
    let storePath = args{"store_path"}.getStr("")
    let frameId = args{"frame_id"}.getStr("")
    let statusStr = args{"status"}.getStr("")
    if storePath.len == 0 or frameId.len == 0 or statusStr.len == 0:
      return errJson("Champs 'store_path', 'frame_id' et 'status' requis")
    var bundle = loadAnalysis(storePath)
    let status = parseHypothesisStatus(statusStr)
    if not bundle.analysis.setHypothesisStatus(frameId, status):
      return errJson("Hypothèse inconnue: " & frameId)
    updateAndSave(storePath, bundle)
    return pretty(%*{
      "ok": true,
      "frame_id": frameId,
      "status": $status,
      "display": bundle.display,
      "analysis": bundle.analysis.toJson()
    })

  proc analyzeWithContext(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let text = args{"text"}.getStr("")
    let context = args{"context"}.getStr("")
    let maxRisk = args{"max_risk"}.getInt(2)
    if text.len == 0: return errJson("Champ 'text' requis")
    if context.len == 0: return errJson("Champ 'context' requis")
    return neuroaSession.analyzeWithContext(text, context, maxRisk).toJson().pretty

  proc listContexts(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let contexts = neuroaSession.listAvailableContexts()
    var arr = newJArray()
    for c in contexts: arr.add(%c)
    return pretty(%*{"contexts": arr, "count": arr.len})

  proc getSkillOptions(args: JsonNode): Future[string] {.async.} =
    ensureNeuroaInit()
    let context = args{"context"}.getStr("")
    let maxRisk = args{"max_risk"}.getInt(2)
    if context.len == 0: return errJson("Champ 'context' requis")
    let options = neuroaSession.suggestOptionsForContext(context, maxRisk)
    var arr = newJArray()
    for o in options:
      arr.add(%*{
        "id": o.id, "label": o.label, "action": o.action,
        "risk": o.risk, "benefit": o.benefit, "when": o.whenText
      })
    return pretty(%*{"options": arr, "count": arr.len})

  reg.register(Tool(
    name: "decode_literal",
    description: "Décode un texte au sens littéral (patterns NeuroA)",
    schema: objectSchema(%*{"text": %*{"type": "string"}}, @["text"]),
    permissions: defaultSafePermissions(),
    action: decodeLiteral
  ))
  reg.register(Tool(
    name: "evaluate_hypotheses",
    description: "Évalue des hypothèses structurées contre un texte reçu",
    schema: objectSchema(%*{
      "text": %*{"type": "string"},
      "retain_dominant": %*{"type": "boolean"}
    }, @["text"]),
    permissions: defaultSafePermissions(),
    action: evaluateHypotheses
  ))
  reg.register(Tool(
    name: "read_reception",
    description: "Analyse la réception attendue d'un texte rédigé",
    schema: objectSchema(%*{"text": %*{"type": "string"}}, @["text"]),
    permissions: defaultSafePermissions(),
    action: readReception
  ))
  reg.register(Tool(
    name: "synthesize_options",
    description: "Synthétise des options d'action à partir d'un contexte",
    schema: objectSchema(%*{"context": %*{"type": "string"}}, @["context"]),
    permissions: defaultSafePermissions(),
    action: synthesizeOptions
  ))
  reg.register(Tool(
    name: "neuroa_pipeline",
    description: "Pipeline NeuroA complet (analyse + brouillons + options)",
    schema: objectSchema(%*{
      "received_text": %*{"type": "string"},
      "own_text": %*{"type": "string"},
      "user_intent": %*{"type": "string"}
    }, @["received_text"]),
    permissions: defaultSafePermissions(),
    action: neuroaPipeline
  ))
  reg.register(Tool(
    name: "entry_pipeline",
    description: "Fixture pipeline: entrée → hypothèses (statut persisté) → options/brouillon",
    schema: objectSchema(%*{
      "received_text": %*{"type": "string"},
      "user_intent": %*{"type": "string"},
      "store_path": %*{"type": "string"}
    }, @["received_text"]),
    permissions: defaultWritePermissions(),
    action: entryPipeline
  ))
  reg.register(Tool(
    name: "set_hypothesis_status",
    description: "Met à jour le statut d'une hypothèse stockée (conservé à l'affichage)",
    schema: objectSchema(%*{
      "store_path": %*{"type": "string"},
      "frame_id": %*{"type": "string"},
      "status": %*{"type": "string", "description": "candidate|retained|discarded|confirmed"}
    }, @["store_path", "frame_id", "status"]),
    permissions: defaultWritePermissions(),
    action: setHypothesisStatusTool
  ))
  reg.register(Tool(
    name: "neuroa_analyze_with_context",
    description: "Analyse contextuelle NeuroA via skills JSON",
    schema: objectSchema(%*{
      "text": %*{"type": "string"},
      "context": %*{"type": "string"},
      "max_risk": %*{"type": "integer"}
    }, @["text", "context"]),
    permissions: defaultSafePermissions(),
    action: analyzeWithContext
  ))
  reg.register(Tool(
    name: "neuroa_list_contexts",
    description: "Liste les contextes NeuroA disponibles",
    schema: objectSchema(%*{}),
    permissions: defaultSafePermissions(),
    action: listContexts
  ))
  reg.register(Tool(
    name: "neuroa_get_skill_options",
    description: "Options de skill pour un contexte NeuroA",
    schema: objectSchema(%*{
      "context": %*{"type": "string"},
      "max_risk": %*{"type": "integer"}
    }, @["context"]),
    permissions: defaultSafePermissions(),
    action: getSkillOptions
  ))
