# Data Quality — Couche Silver

## Objectif

Transformer les données brutes de la couche Bronze en données propres, typées et validées, prêtes à être consommées par la couche Gold pour la construction du schéma en étoile et le calcul des KPI.

Les tables Bronze ne sont **jamais modifiées** : la couche Silver se contente de les lire et produit de nouvelles tables dans le schéma `silver`.

---

## Architecture

```
bronze.beneficiaire       ──►  silver.silver_beneficiaire
                               silver.rejets_beneficiaire

bronze.adhesion_detail    ──►  silver.silver_adhesion
                               silver.rejets_adhesion

bronze.prestations_sante  ──►  silver.silver_prestations
                               silver.rejets_prestations

bronze.dept_region        ──►  silver.silver_dept_region

bronze.meteo_by_dep       ──►  silver.silver_meteo
```

---

## Tables produites

| Table Silver                  | Source Bronze               | Lignes valides | Rejet |
|-------------------------------|-----------------------------|:--------------:|:-----:|
| `silver.silver_beneficiaire`  | `bronze.beneficiaire`       | oui            | oui   |
| `silver.silver_adhesion`      | `bronze.adhesion_detail`    | oui            | oui   |
| `silver.silver_prestations`   | `bronze.prestations_sante`  | oui            | oui   |
| `silver.silver_dept_region`   | `bronze.dept_region`        | oui            | non   |
| `silver.silver_meteo`         | `bronze.meteo_by_dep`       | oui            | non   |
| `silver.rejets_beneficiaire`  | `bronze.beneficiaire`       | —              | —     |
| `silver.rejets_adhesion`      | `bronze.adhesion_detail`    | —              | —     |
| `silver.rejets_prestations`   | `bronze.prestations_sante`  | —              | —     |

---

## Règles de nettoyage par table

### silver_beneficiaire

| Colonne            | Type cible  | Traitement                                                              |
|--------------------|-------------|-------------------------------------------------------------------------|
| `num_beneficiaire` | INTEGER     | `CAST AS INTEGER` — rejet si NULL                                       |
| `sexe`             | TEXT        | `TRIM + UPPER` + normalisation : M/H/HOMME → `Homme`, F/FEMME → `Femme` — rejet si hors liste |
| `regime_social`    | TEXT        | `TRIM + UPPER` — rejet si NULL ou hors liste (`G`, `A`, `L`)           |

**Anomalies détectées dans les données sources :**
- `SEXE = 'M '` (espace parasite) → corrigé par `TRIM` → `Homme`
- `SEXE = 'f'` (minuscule) → corrigé par `UPPER` → `Femme`
- `REGIME_SOCIAL = 'D'` → code inconnu → rejeté

**Déduplication :** `DISTINCT ON (num_beneficiaire)` — une seule ligne par bénéficiaire.

---

### silver_adhesion

| Colonne                        | Type cible    | Traitement                                                          |
|-------------------------------|---------------|---------------------------------------------------------------------|
| `num_adhesion`                | INTEGER       | `CAST AS INTEGER` — rejet si NULL                                   |
| `num_beneficiaire_unique`     | INTEGER       | `CAST AS INTEGER` — rejet si NULL                                   |
| `num_beneficiaire`            | INTEGER       | `CAST AS INTEGER` — rejet si NULL                                   |
| `date_naissance_assure`       | DATE          | `TO_DATE('DD/MM/YYYY')` — rejet si NULL ou date future              |
| `date_naissance_beneficiaire` | DATE          | `TO_DATE('DD/MM/YYYY')` — rejet si NULL ou date future              |
| `age_beneficiaire`            | INTEGER       | Calculé : `exercice_paiement − YEAR(date_naissance)` — rejet si < 0 |
| `primes_acquises`             | NUMERIC(12,2) | `CAST AS NUMERIC` — rejet si négatif                                |
| `prime_garantie`              | BOOLEAN       | `OUI` → `TRUE`, `NON` → `FALSE` — rejet si autre valeur            |
| `type_beneficiaire`           | TEXT          | Valeurs acceptées : `AS` (assuré), `EN` (enfant), `CO` (conjoint)   |
| Autres codes et libellés      | TEXT          | `TRIM` systématique                                                 |

**Déduplication :** `DISTINCT ON (num_adhesion, num_beneficiaire, exercice_paiement)`.

---

### silver_prestations

| Colonne                  | Type cible    | Traitement                                                                   |
|--------------------------|---------------|------------------------------------------------------------------------------|
| `num_sinistre`           | BIGINT        | `CAST AS BIGINT` — rejet si NULL                                             |
| `num_adhesion`           | INTEGER       | `CAST AS INTEGER` — rejet si NULL                                            |
| `num_beneficiaire`       | INTEGER       | `CAST AS INTEGER` — rejet si NULL                                            |
| `num_beneficiaire_sinistre` | INTEGER    | `CAST AS INTEGER` — rejet si NULL                                            |
| `date_debut_soins`       | DATE          | `MAKE_DATE(annee, mois, jour)` avec garde-fou plage — rejet si NULL ou future |
| `date_paiement`          | DATE          | `MAKE_DATE(annee, mois, jour)` — rejet si NULL, future ou < `date_debut_soins` |
| `frais_reel_assure`      | NUMERIC(12,2) | `CAST AS NUMERIC` — rejet si négatif                                         |
| `montant_secu`           | NUMERIC(12,2) | `CAST AS NUMERIC` — rejet si négatif                                         |
| `montant_rembourse`      | NUMERIC(12,2) | `CAST AS NUMERIC` — rejet si négatif                                         |
| `libelle_bareme`         | TEXT          | `TRIM` des espaces parasites en fin de chaîne                                |

**Déduplication :** `SELECT DISTINCT` sur l'ensemble des colonnes.

---

### silver_dept_region

| Colonne            | Type cible | Traitement                                  |
|--------------------|------------|---------------------------------------------|
| `code_departement` | TEXT       | `TRIM` — rejet si NULL                      |
| `nom_departement`  | TEXT       | `TRIM`                                      |
| `code_region`      | INTEGER    | `CAST AS INTEGER` — rejet si NULL           |
| `nom_region`       | TEXT       | `TRIM`                                      |

**Déduplication :** `DISTINCT ON (code_departement)`.

---

### silver_meteo

| Colonne            | Type cible    | Traitement                                         |
|--------------------|---------------|----------------------------------------------------|
| `date_meteo`       | DATE          | `CAST AS DATE` — rejet si NULL ou date future      |
| `code_departement` | TEXT          | `TRIM` — rejet si NULL                             |
| `temp_min`         | NUMERIC(6,2)  | `CAST AS NUMERIC` — rejet si `temp_min > temp_max` |
| `temp_max`         | NUMERIC(6,2)  | `CAST AS NUMERIC`                                  |
| `vent_max`         | NUMERIC(8,2)  | `CAST AS NUMERIC` — rejet si négatif               |
| `precipitation`    | NUMERIC(8,4)  | `CAST AS NUMERIC` — rejet si négatif               |

**Déduplication :** `DISTINCT ON (date_meteo, code_departement)`.

---

## Structure des tables de rejets

Chaque table de rejet (`rejets_beneficiaire`, `rejets_adhesion`, `rejets_prestations`) contient :

| Colonne        | Type      | Description                                    |
|----------------|-----------|------------------------------------------------|
| `ligne_source` | TEXT      | Numéro de ligne dans la table Bronze source    |
| `raison_rejet` | TEXT      | Description explicite de l'anomalie détectée   |
| `date_rejet`   | TIMESTAMP | Horodatage du passage en Silver                |

---

## Tests dbt (models/schema.yml)

| Type de test      | Colonnes concernées                                                                        |
|-------------------|--------------------------------------------------------------------------------------------|
| `not_null`        | Toutes les clés, dates importantes et montants de toutes les tables Silver                 |
| `unique`          | `silver_beneficiaire.num_beneficiaire` · `silver_dept_region.code_departement`             |
| `accepted_values` | `sexe` → Homme/Femme · `regime_social` → G/A/L · `type_beneficiaire` → AS/EN/CO           |
| `relationships`   | `silver_adhesion.num_beneficiaire` → `silver_beneficiaire.num_beneficiaire`               |
|                   | `silver_prestations.num_adhesion` → `silver_adhesion.num_adhesion`                        |
|                   | `silver_prestations.num_beneficiaire_sinistre` → `silver_adhesion.num_beneficiaire_unique` |
|                   | `silver_meteo.code_departement` → `silver_dept_region.code_departement`                   |

---

## Fichiers du projet

```
SIAD-PROJET-silver/
├── dbt_project.yml
├── profiles.yml
├── macros/
│   └── generate_schema_name.sql     ← force le schéma à être exactement "silver"
├── models/
│   ├── sources.yml                  ← déclaration des tables Bronze (lecture seule)
│   ├── schema.yml                   ← tests dbt (not_null, unique, accepted_values, relationships)
│   └── silver/
│       ├── silver_beneficiaire.sql
│       ├── rejets_beneficiaire.sql
│       ├── silver_adhesion.sql
│       ├── rejets_adhesion.sql
│       ├── silver_prestations.sql
│       ├── rejets_prestations.sql
│       ├── silver_dept_region.sql
│       └── silver_meteo.sql
├── scripts/
│   └── run_silver.py                ← exécution directe via psycopg2 (sans dbt CLI)
└── docs/
    └── data_quality.md              ← ce fichier
```

---

## Exécution

### Option A — Script Python (recommandé pour tester rapidement)

```bash
pip install psycopg2-binary
python scripts/run_silver.py
```

Le script crée le schéma `silver`, exécute les 8 tables dans le bon ordre et affiche le nombre de lignes produit par chaque table.

### Option B — dbt CLI

```bash
# Tester la connexion
dbt debug

# Créer toutes les tables Silver
dbt run --select silver.*

# Lancer les tests de qualité
dbt test --select silver.*

# Générer la documentation HTML
dbt docs generate && dbt docs serve
```

---

## Requêtes de contrôle après exécution

```sql
-- Bilan global valides / rejetés
SELECT 'beneficiaire' AS table_source,
       (SELECT COUNT(*) FROM silver.silver_beneficiaire) AS valides,
       (SELECT COUNT(*) FROM silver.rejets_beneficiaire) AS rejetes
UNION ALL
SELECT 'adhesion',
       (SELECT COUNT(*) FROM silver.silver_adhesion),
       (SELECT COUNT(*) FROM silver.rejets_adhesion)
UNION ALL
SELECT 'prestations',
       (SELECT COUNT(*) FROM silver.silver_prestations),
       (SELECT COUNT(*) FROM silver.rejets_prestations);

-- Détail des raisons de rejet
SELECT raison_rejet, COUNT(*) AS nb
FROM silver.rejets_beneficiaire GROUP BY raison_rejet ORDER BY nb DESC;

SELECT raison_rejet, COUNT(*) AS nb
FROM silver.rejets_adhesion GROUP BY raison_rejet ORDER BY nb DESC;

SELECT raison_rejet, COUNT(*) AS nb
FROM silver.rejets_prestations GROUP BY raison_rejet ORDER BY nb DESC;
```

---

## Garanties pour la couche Gold

Les tables Silver garantissent :

- Tous les types sont corrects (`INTEGER`, `DATE`, `NUMERIC`, `BOOLEAN`)
- Aucune valeur NULL sur les colonnes clés et dates importantes
- Aucun montant négatif
- Aucune date future ni incohérente (paiement >= début soins)
- `sexe` et `type_beneficiaire` dans une liste fermée
- Doublons éliminés
- Références intactes entre les tables (FK vérifiées par dbt)

La couche Gold peut construire le schéma en étoile et calculer les KPI directement **sans aucun nettoyage supplémentaire**.
