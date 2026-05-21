from pathlib import Path

import pandas as pd
from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL

BASE_DIR = Path(__file__).resolve().parent

DATA_DIR = BASE_DIR / 'data'
DB_PROPERTIES_FILE = BASE_DIR / 'db.properties'
CHUNK_SIZE = 50_000
SQL_INSERT_CHUNK_SIZE = 1_000


def load_properties(path):
    if not path.exists():
        raise FileNotFoundError(f"Fichier de configuration introuvable : {path}")

    properties = {}
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        key, separator, value = line.partition('=')
        if not separator:
            raise ValueError(f"Ligne invalide dans {path.name} : {line}")
        properties[key.strip()] = value.strip().strip("\"'")

    return properties


# 1. Configuration de la base de donnees
db_config = load_properties(DB_PROPERTIES_FILE)

# Creation du moteur de connexion PostgreSQL
database_url = URL.create(
    drivername='postgresql',
    username=db_config['user'],
    password=db_config['password'],
    host=db_config['host'],
    port=int(db_config.get('port', 5432)),
    database=db_config['database'],
    query={'sslmode': db_config.get('sslmode', 'disable')}
)
engine = create_engine(database_url)

# Assure l'existence du schema bronze avant l'ingestion
with engine.begin() as connection:
    connection.execute(text("CREATE SCHEMA IF NOT EXISTS bronze"))

# 2. Liste des fichiers sources et leurs tables cibles dans le schema bronze.
# Les tables sont prefixees pour que les couches suivantes identifient clairement
# leur origine brute.
sources = {
    'Beneficiaire.csv': {
        'table': 'bronze_beneficiaire',
        'type': 'csv',
    },
    'Adhesion_detail.csv': {
        'table': 'bronze_adhesion_detail',
        'type': 'csv',
    },
    'Prestations_sante.csv': {
        'table': 'bronze_prestations_sante',
        'type': 'csv',
    },
    'Dept_region.csv': {
        'table': 'bronze_dept_region',
        'type': 'csv',
    },
    'MeteoByDep.csv': {
        'table': 'bronze_meteo_by_dep',
        'type': 'csv',
    },
    'Classification_CCN_IDCC218.xlsx': {
        'table': 'bronze_classification_ccn_idcc218',
        'type': 'xlsx',
    },
}

# 3. Boucle d'ingestion (Mode Full Refresh)
for fichier, source in sources.items():
    nom_table = source['table']
    print(f"Extraction de {fichier}...")

    chemin_source = DATA_DIR / fichier
    if not chemin_source.exists():
        raise FileNotFoundError(f"Fichier introuvable : {chemin_source}")

    print(f"Chargement vers le schema bronze dans la table {nom_table}...")

    lignes_chargees = 0
    mode_ecriture = 'replace'

    if source['type'] == 'csv':
        dataframes = pd.read_csv(chemin_source, sep=';', dtype=str, chunksize=CHUNK_SIZE)
    else:
        dataframes = [pd.read_excel(chemin_source, dtype=str)]

    # Lecture par lots pour eviter de charger les gros CSV entierement en memoire.
    for df in dataframes:
        df.to_sql(
            name=nom_table,
            con=engine,
            schema='bronze',
            if_exists=mode_ecriture,
            index=False,
            method='multi',
            chunksize=SQL_INSERT_CHUNK_SIZE
        )
        lignes_chargees += len(df)
        mode_ecriture = 'append'
        print(f"  {lignes_chargees} lignes chargees...")

    print(f"Succes pour la table bronze.{nom_table} ({lignes_chargees} lignes) !\n")

print("Ingestion de la couche Bronze terminee.")
