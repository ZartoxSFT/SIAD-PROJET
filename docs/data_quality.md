# Data Quality - Couche Silver

## Objectif

La couche Silver transforme les tables brutes du schema `bronze` en tables
propres, typees et directement consommables par la couche Gold.

Les tables Bronze restent en lecture seule. Les traitements Silver sont
portes par dbt et produisent :

- des tables valides prefixees `silver_`
- des tables de rejet prefixees `rejets_`

## Sources Bronze

| Table Bronze | Source fichier |
| --- | --- |
| `bronze.bronze_adhesion_detail` | `data/Adhesion_detail.csv` |
| `bronze.bronze_beneficiaire` | `data/Beneficiaire.csv` |
| `bronze.bronze_classification_ccn_idcc218` | `data/Classification_CCN_IDCC218.xlsx` |
| `bronze.bronze_dept_region` | `data/Dept_region.csv` |
| `bronze.bronze_meteo_by_dep` | `data/MeteoByDep.csv` |
| `bronze.bronze_prestations_sante` | `data/Prestations_sante.csv` |

## Tables Produites

| Table Silver | Role |
| --- | --- |
| `silver.silver_adhesion` | Details adhesion nettoyes |
| `silver.silver_beneficiaire` | Beneficiaires nettoyes |
| `silver.silver_classification_cnn` | Classification professionnelle CCN |
| `silver.silver_dept_region` | Referentiel departement / region |
| `silver.silver_meteo` | Meteo journaliere par departement |
| `silver.silver_prestations` | Prestations sante valides |
| `silver.rejets_adhesion` | Lignes adhesion non conformes |
| `silver.rejets_beneficiaire` | Lignes beneficiaire non conformes |
| `silver.rejets_classification_cnn` | Lignes classification non conformes |
| `silver.rejets_meteo` | Lignes meteo non conformes |
| `silver.rejets_prestations` | Prestations rejetees |

## Regles Principales

### silver_adhesion

- normalisation de `NUM_ADHESION_NORMALISE`
- conservation de `NUM_BENEFICIAIRE_UNIQUE`
- nettoyage du code postal sur 5 caracteres
- typage de `EXERCICE_PAIEMENT`
- standardisation des dates de naissance
- conservation des informations contrat : formule, type beneficiaire, profession,
  produit et garantie

### silver_beneficiaire

- nettoyage de l'identifiant beneficiaire
- normalisation du sexe en `Homme` / `Femme`
- application du filtre Talaxie :

```text
SEXE != null and trim(SEXE) in ('M', 'F')
```

- nettoyage du regime social
- exclusion des lignes sans identifiant beneficiaire

### silver_dept_region

- conservation du code departement source, y compris les codes DOM/TOM sur
  trois caracteres comme `971`, `972`, `974`, `987`, `988`
- harmonisation des libelles departement et region
- suppression des doublons sur `code_departement`

### silver_prestations

- nettoyage des identifiants sinistre, adhesion et beneficiaire
- construction de `date_soins`
- construction de `date_remboursement`
- typage des montants
- application du filtre Talaxie :

```text
FRAIS_REEL_ASSURE != null
and MONTANT_SECU != null
and MONTANT_REMBOURSE != null
and FRAIS_REEL_ASSURE >= 0
and MONTANT_SECU >= 0
and MONTANT_REMBOURSE >= 0
```

### silver_meteo

- standardisation de la date meteo
- conservation du format `dd-MM-yyyy`
- nettoyage du code departement
- typage de `tempmin` et `tempmax`
- calcul de `temperature = (temp_min + temp_max) / 2`
- conservation de `2A` et `2B` pour la Corse, meme si le referentiel
  `silver_dept_region` regroupe la Corse sous le code `20`

### silver_classification_cnn

- import du fichier `Classification_CCN_IDCC218.xlsx`
- nettoyage du code profession
- conservation des libelles originaux de categorie, famille metier et intitule
- suppression des doublons
- preparation de la jointure avec `CODE_PROFESSION`

## Resultats Obtenus

Sur la base locale `projetsiad`, les volumes observes sont :

| Table | Lignes |
| --- | ---: |
| `silver.silver_adhesion` | 83 232 |
| `silver.silver_beneficiaire` | 48 903 |
| `silver.silver_classification_cnn` | 41 |
| `silver.silver_dept_region` | 103 |
| `silver.silver_meteo` | 144 000 |
| `silver.silver_prestations` | 1 047 982 |
| `silver.rejets_adhesion` | 0 |
| `silver.rejets_beneficiaire` | 0 |
| `silver.rejets_classification_cnn` | 0 |
| `silver.rejets_meteo` | 0 |
| `silver.rejets_prestations` | 593 |

## Tests dbt

Les tests sont declares dans `models/schema.yml` :

- `not_null` sur les identifiants, dates et montants critiques
- `unique` sur les dimensions de reference
- `accepted_values` sur les valeurs fermees comme le sexe et le type beneficiaire
- `relationships` pour verifier les jointures importantes

Exception documentee : le test de relation entre `silver_meteo` et
`silver_dept_region` ignore `2A` et `2B`, car la source meteo detaille la Corse
alors que le referentiel departement la regroupe sous `20`.

## Execution

Le script recommande lit `db.properties`, injecte les variables necessaires a
dbt, verifie la connexion PostgreSQL, puis lance :

```powershell
python scripts\run_silver.py
```

Le script execute :

```powershell
dbt run --profiles-dir .
dbt test --profiles-dir .
```

Il faut que la couche Bronze existe avant de lancer Silver.
