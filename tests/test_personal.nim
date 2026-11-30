## test_personal.nim — règles d'intention et heuristiques mémoire

import std/unittest
import companion/personal/[intent_rules, memory_heuristics]

suite "Intent rules (FR)":

  test "mémoire explicite":
    let d = analyzeCompanionIntent("Rappelle-toi que je préfère les réponses courtes")
    check d.primaryMode == cmPersonalMemory
    check cisMemoryWrite in d.signals

  test "écriture / rédaction":
    let d = analyzeCompanionIntent("Rédige une réponse formelle à ce message")
    check d.primaryMode == cmWriting
    check cisWriting in d.signals

  test "conversation par défaut":
    let d = analyzeCompanionIntent("Bonjour, comment ça va ?")
    check d.primaryMode == cmConversation

suite "Memory heuristics":

  test "préférence personnelle autorisée":
    let c = classifyPersonalMemory("Je préfère le ton neutre")
    check c.kind == pmkPreference
    let g = evaluatePersonalMemory(c)
    check g.decision == pmdAllow

  test "secret refusé":
    let c = classifyPersonalMemory("Voici mon password secret sk-abc")
    check c.kind == pmkSecret
    let g = evaluatePersonalMemory(c)
    check g.decision == pmdDeny

  test "fait projet hors scope personnel":
    let c = classifyPersonalMemory("Dans ce projet l'architecture utilise SQLite")
    # "projet" wins before "architecture" in the cascade
    check c.kind in {pmkProjectFact, pmkTechnicalDecision}
