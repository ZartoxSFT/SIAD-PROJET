# Modèle Gold — Entrepôt santé

## Grain de la table de faits

Une ligne de `gold.sinistre_fact` représente une prestation médicale / un remboursement.

## Dimensions prévues

- `gold.temps_dim`
- `gold.beneficiaire_dim`
- `gold.adresse_dim`
- `gold.age_dim`
- `gold.contrat_dim`
- `gold.acte_dim`

## Table de faits prévue

- `gold.sinistre_fact`

## Mesures principales

- `frais_reel`
- `montant_secu`
- `montant_rembourse`
- `temperature`
- `anciennete`

## Axes d’analyse

- Temps
- Bénéficiaire
- Adresse / géographie
- Âge / tranche d’âge
- Contrat / formule
- Acte médical