# Modele Gold - Entrepot sante

## Grain de la table de faits

Une ligne de `gold.sinistre_fact` represente une prestation de sante valide,
enrichie avec ses dimensions d'analyse.

Les prestations qui ne respectent pas les regles de qualite sont conservees
dans `gold.rejets_sinistre_fact` avec un motif de rejet.

## Dimensions

- `gold.temps_dim`
- `gold.beneficiaire_dim`
- `gold.adresse_dim`
- `gold.age_dim`
- `gold.contrat_dim`
- `gold.acte_dim`

## Table de faits

- `gold.sinistre_fact`
- `gold.rejets_sinistre_fact`

## Mesures principales

- `frais_reel`
- `montant_secu`
- `montant_rembourse`
- `reste_a_charge = frais_reel - montant_secu - montant_rembourse`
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

## Vues KPI

Les vues KPI sont creees dans le schema `gold` a la fin du build :

- `gold.kpi_global` : indicateurs globaux de sinistralite et remboursement.
- `gold.kpi_annuel` : evolution annuelle des montants, volumes et delais.
- `gold.kpi_region` : analyse geographique par region et departement.
- `gold.kpi_acte` : analyse par acte et categorie d'acte.
- `gold.kpi_contrat` : analyse par formule, type de beneficiaire et profession.
- `gold.kpi_age` : analyse par age et tranche d'age.
- `gold.kpi_rejets` : suivi des lignes rejetees par motif.

Ces vues ne modifient pas les donnees : elles exposent une couche semantique
directement exploitable dans un outil de dashboard.
