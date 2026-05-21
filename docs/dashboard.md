# Dashboard - couche gold

## Objectif

Le dashboard doit permettre de suivre la sinistralite sante, les montants
rembourses, le reste a charge, les delais de remboursement et la qualite du
chargement gold.

## Page 1 - Vue generale

Source principale : `gold.kpi_global`

Indicateurs :

- Nombre de sinistres
- Nombre de beneficiaires
- Nombre de contrats
- Frais reels totaux
- Montant rembourse total
- Reste a charge total
- Taux de prise en charge
- Delai moyen de remboursement

Visuels recommandes :

- Cartes KPI pour les indicateurs globaux
- Courbe annuelle depuis `gold.kpi_annuel`
- Top categories d'actes depuis `gold.kpi_acte`

## Page 2 - Evolution temporelle

Source principale : `gold.kpi_annuel`

Analyses :

- Evolution du nombre de sinistres par annee
- Evolution des frais reels
- Evolution des remboursements
- Evolution du reste a charge
- Delai moyen de remboursement par annee

Filtres :

- Annee
- Trimestre ou mois si l'analyse est construite directement depuis
  `gold.sinistre_fact` et `gold.temps_dim`

## Page 3 - Analyse geographique

Source principale : `gold.kpi_region`

Analyses :

- Sinistres par region et departement
- Frais reels par region
- Reste a charge par region
- Taux de prise en charge par region

Visuels recommandes :

- Carte ou tableau geographique
- Barres triees par montant rembourse
- Tableau detaille region / departement

## Page 4 - Actes medicaux

Source principale : `gold.kpi_acte`

Analyses :

- Repartition par categorie d'acte
- Top actes en volume
- Top actes en montant rembourse
- Frais reel moyen par acte

Filtres :

- Categorie d'acte
- Acte

## Page 5 - Contrats et beneficiaires

Sources principales :

- `gold.kpi_contrat`
- `gold.kpi_age`

Analyses :

- Sinistralite par formule
- Sinistralite par type de beneficiaire
- Analyse par categorie professionnelle
- Analyse par tranche d'age

Visuels recommandes :

- Barres empilees par formule
- Matrice profession / formule
- Histogramme age ou tranche d'age

## Page 6 - Qualite et rejets

Source principale : `gold.kpi_rejets`

Analyses :

- Nombre de rejets par motif
- Taux de rejet par motif
- Identification des principaux blocages de qualite

Cette page sert a expliquer les ecarts entre la source silver et la table de
faits gold. Elle est importante pour justifier les controles de qualite.

## Dashboard HTML livre

Un dashboard HTML autonome peut etre genere avec :

```powershell
python scripts\build_dashboard.py
```

Le script lit `db.properties`, interroge les vues `gold.kpi_*`, puis cree :

- `dashboard/gold_dashboard.html`

Ce fichier peut etre ouvert directement dans un navigateur.
