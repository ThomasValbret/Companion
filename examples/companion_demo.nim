## Companion Demo (offline)
## ========================

import std/[times, strutils, os]
import companion

proc main() =
  echo "=== Demo Companion ===\n"
  let tk = newCompanionToolkit()
  echo "Toolkit initialisé. Contextes: ", tk.listAvailableContexts().len

  let sampleText = """Cher collègue,
Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
Bien à vous."""

  echo "\n--- Analyse ---"
  let analysis = analyzeText(sampleText)
  echo summary(analysis)

  echo "\n--- Brouillons ---"
  let drafts = tk.session.analyzeAndDraft(sampleText, "Accepter sans me défaire")
  for i, d in drafts.drafts:
    echo i, ". ", d.label, " :"
    echo d.text
    echo "   Risques : ", d.risks.join(", "), "\n"

  echo "\n--- Journal ---"
  let id = tk.session.logInteraction(
    category = "travail",
    title = "Réunion équipe",
    whatHappened = "Réunion sur les dossiers",
    myReading = "Le chef a semblé distrait",
    myAction = "J'ai présenté mon protocole calmement",
    outcome = "Protocole accepté sans remarque",
    mood = 1,
    energy = 4,
    tags = @["réunion", "protocole"]
  )
  echo "Entrée ajoutée : id=", $id

  let rid = tk.addReminder("Renouveler carte d'identité", times.now() + 7.days, "admin", 4)
  echo "Rappel ajouté : id=", $rid
  echo "Rappels actifs : ", tk.listActiveReminders().len

when isMainModule:
  main()
