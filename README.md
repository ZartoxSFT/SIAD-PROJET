# SIAD-PROJET

Projet ELT de construction d'un entrepot sante en trois couches :

- `bronze` : ingestion brute des fichiers sources.
- `silver` : nettoyage, typage et standardisation.
- `gold` : modele analytique, table de faits, dimensions, KPI et dashboard.

## Construire la couche gold

Le script `scripts/build_gold.py` lit la configuration dans `db.properties`,
verifie que les tables du schema `silver` existent, recree le schema `gold`,
puis execute `sql/gold.sql`.

```powershell
python scripts\build_gold.py
```

Options utiles :

```powershell
python scripts\build_gold.py --config db.properties --sql sql\gold.sql
python scripts\build_gold.py --no-drop
```

Tables silver requises :

- `silver_adhesion`
- `silver_beneficiaire`
- `silver_classification_cnn`
- `silver_dept_region`
- `silver_meteo`
- `silver_prestations`

## Tables gold produites

- `gold.age_dim`
- `gold.temps_dim`
- `gold.adresse_dim`
- `gold.acte_dim`
- `gold.contrat_dim`
- `gold.beneficiaire_dim`
- `gold.sinistre_fact`
- `gold.rejets_sinistre_fact`

## KPI et dashboard

Le build gold cree aussi les vues suivantes :

- `gold.kpi_global`
- `gold.kpi_annuel`
- `gold.kpi_region`
- `gold.kpi_acte`
- `gold.kpi_contrat`
- `gold.kpi_age`
- `gold.kpi_rejets`

Documentation :

- `docs/gold_model.md`
- `docs/dashboard.md`

## Generer le dashboard HTML

Le dashboard utilise les vues `gold.kpi_*` et produit un fichier HTML local.

```powershell
python scripts\build_dashboard.py
```

Le fichier est genere dans :

- `dashboard/gold_dashboard.html`
