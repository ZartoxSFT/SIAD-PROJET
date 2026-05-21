# SIAD-PROJET

Projet ELT de construction d'un entrepot de donnees sante a partir du sujet
`TP-ELT.pdf`.

Le rendu final est organise en trois couches :

- `bronze` : ingestion brute des fichiers sources dans PostgreSQL.
- `silver` : nettoyage, typage, standardisation et controles dbt.
- `gold` : schema analytique, table de faits, dimensions, KPI et dashboard.

## Structure

```text
SIAD-PROJET/
|-- data/                         # fichiers sources
|-- ingestion_bronze.py           # ingestion brute vers bronze
|-- dbt_project.yml               # projet dbt pour la couche silver
|-- models/
|   |-- sources.yml               # sources bronze
|   |-- schema.yml                # tests dbt
|   `-- silver/                   # modeles silver
|-- scripts/
|   |-- run_silver.py             # lancement dbt run + dbt test
|   |-- build_gold.py             # construction du schema gold
|   `-- build_dashboard.py        # generation du dashboard HTML
|-- sql/
|   |-- gold.sql                  # script complet de la couche gold
|   `-- gold/                     # scripts gold table par table
|-- dashboard/
|   `-- pulse_sante.html          # dashboard genere
`-- docs/                         # documentation projet
```

## Configuration

Creer un fichier local `db.properties` a partir de `db_exemple.properties` :

```properties
host = "localhost"
port = "5432"
user = "username"
password = "password"
database = "projetsiad"
```

Le fichier `db.properties` est ignore par Git.

## Installation

```powershell
python -m pip install -r requirements.txt
```

## Execution Complete

### 1. Construire la couche Bronze

```powershell
python ingestion_bronze.py
```

Tables produites :

- `bronze.bronze_adhesion_detail`
- `bronze.bronze_beneficiaire`
- `bronze.bronze_classification_ccn_idcc218`
- `bronze.bronze_dept_region`
- `bronze.bronze_meteo_by_dep`
- `bronze.bronze_prestations_sante`

### 2. Construire et tester la couche Silver

```powershell
python scripts\run_silver.py
```

Le script lance :

```powershell
dbt run --profiles-dir .
dbt test --profiles-dir .
```

### 3. Construire la couche Gold

```powershell
python scripts\build_gold.py
```

Tables produites :

- `gold.age_dim`
- `gold.temps_dim`
- `gold.adresse_dim`
- `gold.acte_dim`
- `gold.contrat_dim`
- `gold.beneficiaire_dim`
- `gold.sinistre_fact`
- `gold.rejets_sinistre_fact`

Vues KPI produites :

- `gold.kpi_global`
- `gold.kpi_annuel`
- `gold.kpi_region`
- `gold.kpi_acte`
- `gold.kpi_contrat`
- `gold.kpi_age`
- `gold.kpi_rejets`

### 4. Generer le dashboard

```powershell
python scripts\build_dashboard.py
```

Le dashboard est genere dans :

- `dashboard/pulse_sante.html`

## Resultats Obtenus

Volumes valides dans la base locale `projetsiad` :

| Couche | Table | Lignes |
| --- | --- | ---: |
| Bronze | `bronze_adhesion_detail` | 83 232 |
| Bronze | `bronze_beneficiaire` | 48 903 |
| Bronze | `bronze_classification_ccn_idcc218` | 41 |
| Bronze | `bronze_dept_region` | 103 |
| Bronze | `bronze_meteo_by_dep` | 144 000 |
| Bronze | `bronze_prestations_sante` | 1 048 575 |
| Silver | `silver_adhesion` | 83 232 |
| Silver | `silver_beneficiaire` | 48 903 |
| Silver | `silver_classification_cnn` | 41 |
| Silver | `silver_dept_region` | 103 |
| Silver | `silver_meteo` | 144 000 |
| Silver | `silver_prestations` | 1 047 982 |
| Gold | `age_dim` | 112 |
| Gold | `temps_dim` | 1 465 |
| Gold | `adresse_dim` | 3 373 |
| Gold | `acte_dim` | 225 |
| Gold | `beneficiaire_dim` | 48 903 |
| Gold | `contrat_dim` | 83 232 |
| Gold | `sinistre_fact` | 976 078 |

Les volumes Gold ont ete controles avec la base de reference `BI_SIAD`.

## Documentation

- `docs/data_quality.md` : regles et tests de qualite Silver.
- `docs/gold_model.md` : modele analytique Gold.
- `docs/dashboard.md` : structure du dashboard et KPI.
