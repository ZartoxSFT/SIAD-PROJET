import pandas as pd
from sqlalchemy import create_engine, text

# 1. Configuration de la base de données
DB_USER = 'abde'
DB_PASSWORD = 'abde'
DB_HOST = '26.13.90.101' # À remplacer par l'IP Radmin VPN si le script tourne sur une autre machine
DB_PORT = '5432'
DB_NAME = 'projetsiad'

# Création du moteur de connexion PostgreSQL
engine = create_engine(f'postgresql://{DB_USER}:{DB_PASSWORD}@{DB_HOST}:{DB_PORT}/{DB_NAME}')

# Assure l'existence du schema bronze avant l'ingestion
with engine.begin() as connection:
    connection.execute(text("CREATE SCHEMA IF NOT EXISTS bronze"))

# 2. Liste des fichiers CSV et leurs tables cibles dans le schéma bronze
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
    
    # Lecture du CSV. On force le type string (dtype=str) pour être sûr de ne faire 
    # aucune transformation métier ou modification de type non voulue (règle du Bronze).
    df = pd.read_csv(fichier, sep=';', dtype=str) 
    
    print(f"Chargement vers le schéma bronze dans la table {nom_table}...")
    
    # if_exists='replace' permet d'écraser la table si elle existe (Full Refresh)
    # index=False évite de rajouter une colonne d'index inutile
    df.to_sql(name=nom_table, con=engine, schema='bronze', if_exists='replace', index=False)
    
    print(f"Succès pour la table bronze.{nom_table} !\n")

print("Ingestion de la couche Bronze terminée.")