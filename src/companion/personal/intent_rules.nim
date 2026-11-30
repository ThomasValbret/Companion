## Règles linguistiques d'intention (extrait applicatif)
## =====================================================
## Portées depuis nimagent_origine `assistant/intent_priority.nim`.
## Restent dans Companion : heuristiques personnelles FR, hors SDK.

import std/[strutils, sets]

type
  CompanionMode* = enum
    cmConversation
    cmResearch
    cmWriting
    cmPlanning
    cmDocs
    cmAdmin
    cmCode
    cmDebug
    cmPersonalMemory
    cmProjectAssistant
    cmUnknown

  CompanionIntentSignal* = enum
    cisMemoryWrite,
    cisMemoryForget,
    cisCode,
    cisDebug,
    cisDocs,
    cisWriting,
    cisPlanning,
    cisResearch,
    cisConversation

  CompanionIntentDecision* = object
    primaryMode*: CompanionMode
    signals*: set[CompanionIntentSignal]
    confidence*: float
    warnings*: seq[string]
    mixedIntent*: bool

proc analyzeCompanionIntent*(prompt: string): CompanionIntentDecision =
  ## Détecte l'intention principale à partir de mots-clés FR.
  let lowerPrompt = prompt.toLowerAscii()
  var signals: set[CompanionIntentSignal] = {}
  var warnings: seq[string] = @[]

  let hasMemoryWrite = lowerPrompt.contains("rappelle-toi") or
                       lowerPrompt.contains("souviens-toi") or
                       lowerPrompt.contains("retiens") or
                       lowerPrompt.contains("mémorise") or
                       lowerPrompt.contains("note que") or
                       lowerPrompt.contains("garde en mémoire") or
                       lowerPrompt.contains("à l'avenir") or
                       lowerPrompt.contains("désormais")

  let hasMemoryForget = lowerPrompt.contains("oublie que") or
                        lowerPrompt.contains("supprime de ta mémoire") or
                        lowerPrompt.contains("ne retiens pas")

  let hasDebug = lowerPrompt.contains("corrige") or lowerPrompt.contains("bug") or lowerPrompt.contains("erreur")
  let hasCode = lowerPrompt.contains("code") or lowerPrompt.contains("implémente") or lowerPrompt.contains("fonction") or lowerPrompt.contains("patch")
  let hasDocs = lowerPrompt.contains("résume") or lowerPrompt.contains("document") or lowerPrompt.contains("doc") or lowerPrompt.contains("explique") or lowerPrompt.contains("compare")
  let hasWriting = lowerPrompt.contains("écris") or lowerPrompt.contains("rédige") or lowerPrompt.contains("reformule") or lowerPrompt.contains("prépare un message")
  let hasPlanning = lowerPrompt.contains("planning") or lowerPrompt.contains("organise")
  let hasResearch = lowerPrompt.contains("recherche") or lowerPrompt.contains("cherche sur")

  if hasMemoryWrite: signals.incl(cisMemoryWrite)
  if hasMemoryForget: signals.incl(cisMemoryForget)
  if hasDebug:
    if lowerPrompt.contains("sans modifier") or lowerPrompt.contains("ne modifie pas"):
      signals.incl(cisDocs)
    else:
      signals.incl(cisDebug)
  if hasCode:
    if lowerPrompt.contains("sans modifier") or lowerPrompt.contains("ne modifie pas"):
      signals.incl(cisDocs)
    else:
      signals.incl(cisCode)
  if hasDocs: signals.incl(cisDocs)
  if hasWriting: signals.incl(cisWriting)
  if hasPlanning: signals.incl(cisPlanning)
  if hasResearch: signals.incl(cisResearch)

  if signals.len == 0:
    signals.incl(cisConversation)

  var primaryMode = cmConversation
  var mixedIntent = false

  if cisMemoryWrite in signals or cisMemoryForget in signals:
    primaryMode = cmPersonalMemory
    if (signals - {cisMemoryWrite, cisMemoryForget, cisConversation}).len > 0:
      mixedIntent = true
      warnings.add("Mixed intent detected: memory action combined with other tasks.")
  elif cisDebug in signals:
    primaryMode = cmDebug
  elif cisCode in signals:
    primaryMode = cmCode
  elif cisWriting in signals:
    primaryMode = cmWriting
  elif cisDocs in signals:
    primaryMode = cmDocs
  elif cisPlanning in signals:
    primaryMode = cmPlanning
  elif cisResearch in signals:
    primaryMode = cmResearch
  elif lowerPrompt.contains("projet"):
    primaryMode = cmProjectAssistant
  else:
    primaryMode = cmConversation

  result = CompanionIntentDecision(
    primaryMode: primaryMode,
    signals: signals,
    confidence: if mixedIntent: 0.6 else: 0.9,
    warnings: warnings,
    mixedIntent: mixedIntent
  )
