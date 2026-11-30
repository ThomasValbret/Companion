## NeuroA standalone demo (offline)

import companion

proc main() =
  let session = newNeuroASession()
  let sample = """Cher collègue,
Compte tenu des recommandations du service, je souhaite que vous ayez la première semaine un seul dossier comme référent. Nous ferons le point en fin de semaine avant d'adapter votre charge. Je remercie d'avance du respect de ces consignes.
Bien à vous."""

  echo "=== Décodeur Littéral ==="
  echo toTable(session.decodeLiteral(sample))
  echo "\n=== Évaluation des hypothèses ==="
  var cert = session.evaluateHypotheses(sample)
  cert.retainDominant()
  echo toTable(cert)
  echo "\n=== Options ==="
  echo toTable(session.getOptions(sample))

when isMainModule:
  main()
