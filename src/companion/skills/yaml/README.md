# NeuroA Skills YAML

Base de skills pour l'analyse de communication dans différents contextes.
Format YAML, modifiable sans recompilation.

## Structure

```
yaml/
  core/
    patterns_base.yaml       # Niveaux de granularité, règles structurales, risk markers
  professional/
    administrative.yaml      # Milieu administratif/bureaucratique
    agriculture.yaml         # Agriculture, élevage
    artisanat.yaml           # Artisanat, métiers manuels
    arts.yaml                # Arts, spectacles vivants
    construction.yaml        # Bâtiment, travaux publics
    education.yaml           # Enseignement, éducation
    finance.yaml             # Banque, finance, gestion de patrimoine
    hospitality.yaml         # Hôtellerie, restauration
    legal.yaml               # Juridique, avocats, notaires
    medical.yaml             # Médical, hospitalier
    retail.yaml              # Commerce de détail
    social_work.yaml         # Travail social, médiation
    tech.yaml                # Tech, développement informatique
    transport.yaml           # Transport, logistique
  social/
    afterwork.yaml           # Afterwork, apéros entre collègues
    conflict_resolution.yaml # Résolution de conflits, confrontation
    family_meal.yaml         # Repas en famille
    friendly_meeting.yaml    # Rencontres amicales
    public_event.yaml        # Événements publics, réunions citoyennes
    romantic_date.yaml       # Rendez-vous amoureux
  templates/
    skill_template.yaml      # Template pour ajouter un nouveau contexte
```

## Format YAML

Chaque skill suit le schéma :

- `name` : identifier court
- `description` : description du milieu
- `version` : version du skill
- `domain` : caractéristiques du domaine
- `patterns` : patterns de communication (dit/fait, règle structurale, risk level)
- `options` : actions possibles avec risque/bénéfice

## Génération JSON

Les fichiers JSON correspondants sont générés dans `../json/` pour être lus par le parser Nim (`skill_parser.nim`) :

```bash
ruby /tmp/convert_yaml.rb   # ou tout convertisseur YAML→JSON
```

## Ajouter un nouveau contexte

1. Copier `templates/skill_template.yaml`
2. Remplacer les valeurs entre `<chevrons>`
3. Générer le JSON
4. Relancer `nim check src/nimagent.nim`

## Règles structurales disponibles

- `forme_fonction` : corrélation forme-fonction
- `proxy` : détection de proxy
- `asymetrie_distribution` : asymétrie de distribution
- `impossibilite_refutation` : impossibilité de la réfutation directe
- `changement_cadre` : changement de cadre imposé

## Niveaux de risque (patterns)

- `low` (faible)
- `medium` (moyen)
- `high` (élevé)
- `critical` (critique)

## Niveaux de risque (options)

- `0` : sans risque
- `1` : risque faible
- `2` : risque modéré

## Principes de conception

1. **Neutre** : Aucun nom propre, aucune identité
2. **Générique** : Les patterns s'appliquent à tout individu dans la situation
3. **Encodé** : Les termes sensibles sont remplacés par des codes ou des descriptions indirectes
4. **Extensible** : Ajouter un nouveau contexte = créer un fichier YAML
