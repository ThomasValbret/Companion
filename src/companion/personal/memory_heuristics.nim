## Heuristiques personnelles d'écriture mémoire
## ============================================
## Portées depuis nimagent_origine `memory/memory_write_gate.nim`.
## Conservées ici (périmètre applicatif Companion), sans dupliquer le SDK.

import std/[strutils, json]

type
  PersonalMemoryKind* = enum
    pmkPreference
    pmkHabit
    pmkProjectFact
    pmkTechnicalDecision
    pmkEpisodic
    pmkUserInstruction
    pmkSecret
    pmkSensitive
    pmkUnknown

  PersonalMemoryScope* = enum
    pmsPersonal
    pmsProject
    pmsTechnical
    pmsSession
    pmsGlobal

  PersonalMemoryDecision* = enum
    pmdAllow
    pmdAskUser
    pmdDeny
    pmdEphemeralOnly

  PersonalMemoryCandidate* = object
    kind*: PersonalMemoryKind
    scope*: PersonalMemoryScope
    content*: string
    confidence*: float
    sensitivity*: int
    tags*: seq[string]

  PersonalMemoryGateResult* = object
    decision*: PersonalMemoryDecision
    candidate*: PersonalMemoryCandidate
    warnings*: seq[string]
    reason*: string

proc classifyPersonalMemory*(text: string): PersonalMemoryCandidate =
  ## Heuristiques FR pour classer une intention mémoire personnelle.
  let lowerText = text.toLowerAscii()
  var kind = pmkPreference
  var scope = pmsPersonal
  var sensitivity = 0

  if lowerText.contains("sk-") or lowerText.contains("api key") or lowerText.contains("password") or
     lowerText.contains("secret") or lowerText.contains("mot de passe"):
    kind = pmkSecret
    sensitivity = 10
  elif lowerText.contains("préfère") or lowerText.contains("goût") or lowerText.contains("habitude"):
    if lowerText.contains("habitude"): kind = pmkHabit
    else: kind = pmkPreference
  elif lowerText.contains("projet") or lowerText.contains("dans ce dossier"):
    kind = pmkProjectFact
    scope = pmsProject
  elif lowerText.contains("technique") or lowerText.contains("architecture"):
    kind = pmkTechnicalDecision
    scope = pmsTechnical
  elif lowerText.contains("aujourd'hui") or lowerText.contains("hier") or lowerText.contains("en ce moment"):
    kind = pmkEpisodic
    scope = pmsSession
  elif lowerText.contains("fais ça") or lowerText.contains("instruction"):
    kind = pmkUserInstruction
  else:
    kind = pmkUnknown

  result = PersonalMemoryCandidate(
    kind: kind,
    scope: scope,
    content: text,
    confidence: 0.9,
    sensitivity: sensitivity,
    tags: @[]
  )

proc evaluatePersonalMemory*(candidate: PersonalMemoryCandidate; allowWrite = true): PersonalMemoryGateResult =
  var decision = pmdAskUser
  var warnings: seq[string] = @[]
  var reason = ""

  if not allowWrite:
    return PersonalMemoryGateResult(
      decision: pmdDeny,
      candidate: candidate,
      warnings: @["Policy forbids memory write"],
      reason: "Memory write explicitly disabled"
    )

  if candidate.kind == pmkSecret or candidate.sensitivity >= 8:
    return PersonalMemoryGateResult(
      decision: pmdDeny,
      candidate: candidate,
      warnings: @["Contains potential secret or high sensitivity data"],
      reason: "Secrets cannot be stored in memory"
    )

  let lowerContent = candidate.content.toLowerAscii()
  if lowerContent.contains("api_key") or lowerContent.contains("sk-") or lowerContent.contains("password"):
    return PersonalMemoryGateResult(
      decision: pmdDeny,
      candidate: candidate,
      warnings: @["Hardcoded secret detected"],
      reason: "Secrets cannot be stored in memory"
    )

  if candidate.kind == pmkSensitive or (candidate.sensitivity >= 4 and candidate.sensitivity < 8):
    return PersonalMemoryGateResult(
      decision: pmdAskUser,
      candidate: candidate,
      warnings: @["Data is sensitive"],
      reason: "Requires explicit user confirmation for sensitive info"
    )

  if candidate.kind == pmkProjectFact:
    if candidate.scope notin {pmsProject, pmsGlobal, pmsTechnical}:
      warnings.add("Project fact should not have personal scope")
      decision = pmdAskUser
      reason = "Scope mismatch, asking user to confirm project fact"
    else:
      decision = pmdAllow
      reason = "Valid project fact"
  elif candidate.kind == pmkTechnicalDecision:
    if candidate.scope == pmsPersonal:
      warnings.add("Technical decision stored as personal instead of technical/project")
      decision = pmdAskUser
      reason = "Scope mismatch"
    else:
      decision = pmdAllow
      reason = "Valid technical decision"
  elif candidate.kind in {pmkPreference, pmkHabit}:
    if candidate.confidence > 0.8:
      decision = pmdAllow
      reason = "High confidence user preference/habit"
    else:
      decision = pmdAskUser
      reason = "Low confidence user preference, needs confirmation"
  elif candidate.kind == pmkEpisodic:
    decision = pmdEphemeralOnly
    reason = "Episodic facts are ephemeral by default"
  else:
    decision = pmdAskUser
    reason = "Unknown or ambiguous intent"

  result = PersonalMemoryGateResult(
    decision: decision,
    candidate: candidate,
    warnings: warnings,
    reason: reason
  )

proc toJson*(r: PersonalMemoryGateResult): JsonNode =
  %*{
    "decision": $r.decision,
    "kind": $r.candidate.kind,
    "scope": $r.candidate.scope,
    "content": r.candidate.content,
    "confidence": r.candidate.confidence,
    "sensitivity": r.candidate.sensitivity,
    "warnings": r.warnings,
    "reason": r.reason
  }
