# Modele Gold - Entrepot sante

## Grain de la table de faits

Une ligne de `gold.sinistre_fact` represente une prestation de sante remboursee.

## Dimensions

- `gold.temps_dim`
- `gold.beneficiaire_dim`
- `gold.adresse_dim`
- `gold.age_dim`
- `gold.contrat_dim`
- `gold.acte_dim`
- `gold.profession_dim`

## Table de faits

- `gold.sinistre_fact`

## Mesures principales

- `frais_reel`
- `montant_secu`
- `montant_rembourse`
- `temperature`
- `anciennete`

## Axes d'analyse

- Temps de soin et de remboursement
- Beneficiaire
- Adresse et geographie
- Age
- Contrat
- Acte medical
- Profession / classification CCN
