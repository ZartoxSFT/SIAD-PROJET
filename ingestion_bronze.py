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
        properties[key.strip()] = value.strip()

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

# 2. Liste des fichiers CSV et leurs tables cibles dans le schema bronze
fichiers_csv = {
    'Beneficiaire.csv': 'beneficiaire',
    'Adhesion_detail.csv': 'adhesion_detail',
    'Prestations_sante.csv': 'prestations_sante',
    'Dept_region.csv': 'dept_region',
    'MeteoByDep.csv': 'meteo_by_dep'
}

# 3. Boucle d'ingestion (Mode Full Refresh)
for fichier, nom_table in fichiers_csv.items():
    print(f"Extraction de {fichier}...")

    chemin_csv = DATA_DIR / fichier
    if not chemin_csv.exists():
        raise FileNotFoundError(f"Fichier introuvable : {chemin_csv}")

    print(f"Chargement vers le schema bronze dans la table {nom_table}...")

    lignes_chargees = 0
    mode_ecriture = 'replace'

    # Lecture par lots pour eviter de charger les gros CSV entierement en memoire.
    for df in pd.read_csv(chemin_csv, sep=';', dtype=str, chunksize=CHUNK_SIZE):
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
