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

## Pre-requis

Avant de lancer le projet, les elements suivants doivent etre disponibles :

- Python 3 avec `pip`.
- PostgreSQL installe et accessible.
- Un gestionnaire de base de donnees, par exemple pgAdmin ou DBeaver.
- La base de donnees `projetsiad` creee dans le gestionnaire de base.
- Les fichiers sources places dans le dossier `data/`.

Les schemas `bronze`, `silver` et `gold` sont ensuite crees ou alimentes par les
scripts du projet.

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

## Repartition des Roles

Le projet a ete realise par :

- MESSAOUDI Amin
- BEN MOHA Abderrahim
- BENNANI Ilyass
- BONTEMPS Flavien
- EL BOUAZZAOUI Ali
- NADIR Ayoub

La repartition du travail a ete la suivante :

| Role | Responsabilites principales |
| --- | --- |
| MESSAOUDI Amin et BEN MOHA Abderrahim | Mise en place de la base PostgreSQL, installation de Radmin VPN sur chaque poste, connexion a une session commune et configuration des profils de connexion a la base de donnees. |
| MESSAOUDI Amin et BEN MOHA Abderrahim | Realisation de la couche Bronze : preparation de l'ingestion, chargement des fichiers sources dans PostgreSQL et verification des tables brutes. |
| BENNANI Ilyass et BONTEMPS Flavien | Realisation de la couche Silver : nettoyage, typage, standardisation des donnees et controles de qualite avec dbt. |
| EL BOUAZZAOUI Ali et NADIR Ayoub | Realisation de la couche Gold : construction du modele analytique, dimensions, table de faits, KPI et dashboard final. |

Chaque binome a egalement participe aux tests de bout en bout afin de verifier
la coherence entre les couches Bronze, Silver, Gold et le dashboard.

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

Options utiles :

```powershell
python scripts\run_silver.py --run-only   # construire Silver sans lancer les tests
python scripts\run_silver.py --test-only  # tester Silver sans recreer les tables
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

## Depot Git

Le projet est disponible sur GitHub :

- https://github.com/ZartoxSFT/SIAD-PROJET.git

Le rendu ZIP contient les elements de la branche `main`. Le depot Git permet
egalement de consulter les branches individuellement afin de suivre le travail
realise sur les differentes couches du projet.

Branches principales :

- `main` : version finale du projet.
- `bronze` : travaux lies a l'ingestion brute.
- `silver` : travaux lies au nettoyage, aux transformations dbt et aux tests.
- `gold` : travaux lies au modele analytique, aux KPI et au dashboard.
