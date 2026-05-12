# -*- coding: utf-8 -*-
"""
Script d'execution de la couche Silver
Connexion directe a PostgreSQL via psycopg2
"""

import sys
import io
import psycopg2
from datetime import datetime

# Force UTF-8 sur le terminal Windows
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')

# ─────────────────────────────────────────────
# CONFIGURATION
# ─────────────────────────────────────────────
DB_CONFIG = {
    "host":     "26.13.90.101",
    "port":     5432,
    "dbname":   "projetsiad",
    "user":     "ilyass",
    "password": "ilyass",
}

# ─────────────────────────────────────────────
# MODÈLES SILVER
# Colonnes Bronze entre guillemets doubles car créées en MAJUSCULES
# CTE "analyse" renommé en "detection" (mot réservé PostgreSQL)
# ─────────────────────────────────────────────

MODELS = [

    # ── 1. Beneficiaire ──────────────────────
    ("silver_beneficiaire", """
        DROP TABLE IF EXISTS silver.silver_beneficiaire;
        CREATE TABLE silver.silver_beneficiaire AS
        WITH source AS (
            SELECT ROW_NUMBER() OVER () AS ligne_source,
                   "NUM_BENEFICIAIRE",
                   "SEXE",
                   "REGIME_SOCIAL"
            FROM bronze.beneficiaire
        ),
        cleaned AS (
            SELECT ligne_source,
                   CAST("NUM_BENEFICIAIRE" AS INTEGER) AS num_beneficiaire,
                   CASE
                       WHEN TRIM(UPPER("SEXE")) IN ('M','H','HOMME') THEN 'Homme'
                       WHEN TRIM(UPPER("SEXE")) IN ('F','FEMME')     THEN 'Femme'
                       ELSE NULL
                   END                              AS sexe,
                   TRIM(UPPER("REGIME_SOCIAL"))     AS regime_social
            FROM source
        ),
        valides AS (
            SELECT * FROM cleaned
            WHERE num_beneficiaire IS NOT NULL
              AND sexe             IS NOT NULL
              AND regime_social    IS NOT NULL
              AND regime_social    IN ('G','A','L')
        )
        SELECT DISTINCT ON (num_beneficiaire)
               num_beneficiaire, sexe, regime_social
        FROM valides
        ORDER BY num_beneficiaire;
    """),

    ("rejets_beneficiaire", """
        DROP TABLE IF EXISTS silver.rejets_beneficiaire;
        CREATE TABLE silver.rejets_beneficiaire AS
        WITH source AS (
            SELECT ROW_NUMBER() OVER () AS ligne_source,
                   "NUM_BENEFICIAIRE",
                   "SEXE",
                   "REGIME_SOCIAL"
            FROM bronze.beneficiaire
        ),
        detection AS (
            SELECT ligne_source,
                   CASE
                       WHEN "NUM_BENEFICIAIRE" IS NULL
                           THEN 'NUM_BENEFICIAIRE manquant'
                       WHEN "SEXE" IS NULL OR TRIM(UPPER("SEXE")) NOT IN ('M','H','HOMME','F','FEMME')
                           THEN 'SEXE invalide : ' || COALESCE(QUOTE_LITERAL(TRIM("SEXE")), 'NULL')
                       WHEN "REGIME_SOCIAL" IS NULL
                           THEN 'REGIME_SOCIAL manquant'
                       WHEN TRIM(UPPER("REGIME_SOCIAL")) NOT IN ('G','A','L')
                           THEN 'REGIME_SOCIAL inconnu : ' || COALESCE(QUOTE_LITERAL(TRIM("REGIME_SOCIAL")), 'NULL')
                       ELSE NULL
                   END AS raison_rejet
            FROM source
        )
        SELECT ligne_source::TEXT, raison_rejet, CURRENT_TIMESTAMP AS date_rejet
        FROM detection
        WHERE raison_rejet IS NOT NULL;
    """),

    # ── 2. Dept Region ───────────────────────
    ("silver_dept_region", """
        DROP TABLE IF EXISTS silver.silver_dept_region;
        CREATE TABLE silver.silver_dept_region AS
        WITH cleaned AS (
            SELECT TRIM("DEPARTMENTCODE")        AS code_departement,
                   TRIM("DEPARTMENTNAME")        AS nom_departement,
                   CAST("REGIONCODE" AS INTEGER) AS code_region,
                   TRIM("REGIONNAME")            AS nom_region
            FROM bronze.dept_region
            WHERE "DEPARTMENTCODE" IS NOT NULL
              AND "REGIONCODE"     IS NOT NULL
        )
        SELECT DISTINCT ON (code_departement)
               code_departement, nom_departement, code_region, nom_region
        FROM cleaned
        ORDER BY code_departement;
    """),

    # ── 3. Meteo ─────────────────────────────
    ("silver_meteo", """
        DROP TABLE IF EXISTS silver.silver_meteo;
        CREATE TABLE silver.silver_meteo AS
        WITH cleaned AS (
            SELECT CAST(date AS DATE)            AS date_meteo,
                   TRIM(departement)             AS code_departement,
                   CAST(tempmin AS NUMERIC(6,2)) AS temp_min,
                   CAST(tempmax AS NUMERIC(6,2)) AS temp_max,
                   CAST(ventmax AS NUMERIC(8,2)) AS vent_max,
                   CAST(precip  AS NUMERIC(8,4)) AS precipitation
            FROM bronze.meteo_by_dep
            WHERE date        IS NOT NULL
              AND departement IS NOT NULL
        ),
        valides AS (
            SELECT * FROM cleaned
            WHERE date_meteo    <= CURRENT_DATE
              AND temp_min      <= temp_max
              AND vent_max      >= 0
              AND precipitation >= 0
        )
        SELECT DISTINCT ON (date_meteo, code_departement)
               date_meteo, code_departement, temp_min, temp_max, vent_max, precipitation
        FROM valides
        ORDER BY date_meteo, code_departement;
    """),

    # ── 4. Adhesion ──────────────────────────
    ("silver_adhesion", """
        DROP TABLE IF EXISTS silver.silver_adhesion;
        CREATE TABLE silver.silver_adhesion AS
        WITH typed AS (
            SELECT CAST("NUM_ADHESION_NORMALISE"  AS INTEGER)       AS num_adhesion,
                   CAST("NUM_BENEFICIAIRE_UNIQUE" AS INTEGER)       AS num_beneficiaire_unique,
                   TO_DATE("DATE_NAISSANCE_ASSURE",        'DD/MM/YYYY') AS date_naissance_assure,
                   TRIM("CODE_POSTAL")                              AS code_postal,
                   CAST("EXERCICE_PAIEMENT"       AS INTEGER)       AS exercice_paiement,
                   CAST("NUM_BENEFICIAIRE"        AS INTEGER)       AS num_beneficiaire,
                   TRIM("TYPE_BENEFICIAIRE")                        AS type_beneficiaire,
                   TO_DATE("DATE_NAISSANCE_BENEFICIAIRE", 'DD/MM/YYYY') AS date_naissance_beneficiaire,
                   TRIM("CODE_PROFESSION")                          AS code_profession,
                   TRIM("CODE_PRODUIT")                             AS code_produit,
                   TRIM("CODE_FRACTIONNEMENT")                      AS code_fractionnement,
                   TRIM("CODE_GARANTIE")                            AS code_garantie,
                   TRIM("FORMULE")                                  AS formule,
                   CAST("PRIMES_ACQUISES" AS NUMERIC(12,2))         AS primes_acquises,
                   CAST("CODE_AGENT"      AS BIGINT)                AS code_agent,
                   CAST("CODE_REGION"     AS INTEGER)               AS code_region,
                   CASE
                       WHEN TRIM(UPPER("PRIME_GARANTIE")) = 'OUI' THEN TRUE
                       WHEN TRIM(UPPER("PRIME_GARANTIE")) = 'NON' THEN FALSE
                       ELSE NULL
                   END AS prime_garantie
            FROM bronze.adhesion_detail
        ),
        with_age AS (
            SELECT *,
                   (exercice_paiement
                    - EXTRACT(YEAR FROM date_naissance_beneficiaire)::INTEGER
                   ) AS age_beneficiaire
            FROM typed
        ),
        valides AS (
            SELECT * FROM with_age
            WHERE num_adhesion                IS NOT NULL
              AND num_beneficiaire_unique     IS NOT NULL
              AND num_beneficiaire            IS NOT NULL
              AND exercice_paiement           IS NOT NULL
              AND date_naissance_assure       IS NOT NULL
              AND date_naissance_beneficiaire IS NOT NULL
              AND date_naissance_assure       <= CURRENT_DATE
              AND date_naissance_beneficiaire <= CURRENT_DATE
              AND age_beneficiaire            >= 0
              AND primes_acquises             >= 0
              AND prime_garantie              IS NOT NULL
              AND type_beneficiaire           IN ('AS','EN','CO')
        )
        SELECT DISTINCT ON (num_adhesion, num_beneficiaire, exercice_paiement)
               num_adhesion, num_beneficiaire_unique, date_naissance_assure,
               code_postal, exercice_paiement, num_beneficiaire, type_beneficiaire,
               date_naissance_beneficiaire, age_beneficiaire, code_profession,
               code_produit, code_fractionnement, code_garantie, formule,
               primes_acquises, code_agent, code_region, prime_garantie
        FROM valides
        ORDER BY num_adhesion, num_beneficiaire, exercice_paiement;
    """),

    ("rejets_adhesion", """
        DROP TABLE IF EXISTS silver.rejets_adhesion;
        CREATE TABLE silver.rejets_adhesion AS
        WITH typed AS (
            SELECT ROW_NUMBER() OVER ()              AS ligne_source,
                   "NUM_ADHESION_NORMALISE",
                   "NUM_BENEFICIAIRE_UNIQUE",
                   "EXERCICE_PAIEMENT",
                   "NUM_BENEFICIAIRE",
                   TRIM("TYPE_BENEFICIAIRE")         AS type_beneficiaire,
                   CAST("PRIMES_ACQUISES" AS NUMERIC(12,2)) AS primes_acquises,
                   CASE
                       WHEN TRIM(UPPER("PRIME_GARANTIE")) = 'OUI' THEN TRUE
                       WHEN TRIM(UPPER("PRIME_GARANTIE")) = 'NON' THEN FALSE
                       ELSE NULL
                   END AS prime_garantie,
                   TO_DATE("DATE_NAISSANCE_ASSURE",        'DD/MM/YYYY') AS date_naissance_assure,
                   TO_DATE("DATE_NAISSANCE_BENEFICIAIRE",  'DD/MM/YYYY') AS date_naissance_beneficiaire
            FROM bronze.adhesion_detail
        ),
        with_age AS (
            SELECT *,
                   CASE
                       WHEN date_naissance_beneficiaire IS NOT NULL AND "EXERCICE_PAIEMENT" IS NOT NULL
                       THEN CAST("EXERCICE_PAIEMENT" AS INTEGER)
                            - EXTRACT(YEAR FROM date_naissance_beneficiaire)::INTEGER
                       ELSE NULL
                   END AS age_beneficiaire
            FROM typed
        ),
        detection AS (
            SELECT ligne_source,
                   CASE
                       WHEN "NUM_ADHESION_NORMALISE"      IS NULL THEN 'NUM_ADHESION_NORMALISE manquant'
                       WHEN "NUM_BENEFICIAIRE_UNIQUE"     IS NULL THEN 'NUM_BENEFICIAIRE_UNIQUE manquant'
                       WHEN "NUM_BENEFICIAIRE"            IS NULL THEN 'NUM_BENEFICIAIRE manquant'
                       WHEN "EXERCICE_PAIEMENT"           IS NULL THEN 'EXERCICE_PAIEMENT manquant'
                       WHEN date_naissance_assure         IS NULL THEN 'DATE_NAISSANCE_ASSURE invalide'
                       WHEN date_naissance_beneficiaire   IS NULL THEN 'DATE_NAISSANCE_BENEFICIAIRE invalide'
                       WHEN date_naissance_assure > CURRENT_DATE  THEN 'DATE_NAISSANCE_ASSURE dans le futur'
                       WHEN date_naissance_beneficiaire > CURRENT_DATE THEN 'DATE_NAISSANCE_BENEFICIAIRE dans le futur'
                       WHEN age_beneficiaire IS NOT NULL AND age_beneficiaire < 0 THEN 'Age negatif : ' || age_beneficiaire::TEXT
                       WHEN primes_acquises < 0          THEN 'PRIMES_ACQUISES negatives : ' || primes_acquises::TEXT
                       WHEN prime_garantie IS NULL        THEN 'PRIME_GARANTIE invalide (ni OUI ni NON)'
                       WHEN type_beneficiaire NOT IN ('AS','EN','CO') THEN 'TYPE_BENEFICIAIRE inconnu : ' || COALESCE(type_beneficiaire,'NULL')
                       ELSE NULL
                   END AS raison_rejet
            FROM with_age
        )
        SELECT ligne_source::TEXT, raison_rejet, CURRENT_TIMESTAMP AS date_rejet
        FROM detection WHERE raison_rejet IS NOT NULL;
    """),

    # ── 5. Prestations ───────────────────────
    ("silver_prestations", """
        DROP TABLE IF EXISTS silver.silver_prestations;
        CREATE TABLE silver.silver_prestations AS
        WITH typed AS (
            SELECT CAST("NUM_SINISTRE"              AS BIGINT)        AS num_sinistre,
                   CAST("NUM_ADHESION"              AS INTEGER)       AS num_adhesion,
                   TRIM("ACTE")                                       AS acte,
                   TRIM("DESIGNATION_ACTE")                          AS designation_acte,
                   TRIM("LIBELLE_BAREME")                            AS libelle_bareme,
                   CAST("NUM_BENEFICIAIRE"          AS INTEGER)       AS num_beneficiaire,
                   CAST("NUM_BENEFICIAIRE_SINISTRE" AS INTEGER)       AS num_beneficiaire_sinistre,
                   CASE
                       WHEN CAST("ANNEE_DEBUT_SOINS" AS INTEGER) BETWEEN 1900 AND 2099
                        AND CAST("MOIS_DEBUT_SOINS"  AS INTEGER) BETWEEN 1    AND 12
                        AND CAST("JOUR_DEBUT_SOINS"  AS INTEGER) BETWEEN 1    AND 31
                       THEN MAKE_DATE(CAST("ANNEE_DEBUT_SOINS" AS INTEGER),
                                      CAST("MOIS_DEBUT_SOINS"  AS INTEGER),
                                      CAST("JOUR_DEBUT_SOINS"  AS INTEGER))
                       ELSE NULL
                   END AS date_debut_soins,
                   CASE
                       WHEN CAST("ANNEE_PAIEMENT" AS INTEGER) BETWEEN 1900 AND 2099
                        AND CAST("MOIS_PAIEMENT"  AS INTEGER) BETWEEN 1    AND 12
                        AND CAST("JOUR_PAIEMENT"  AS INTEGER) BETWEEN 1    AND 31
                       THEN MAKE_DATE(CAST("ANNEE_PAIEMENT" AS INTEGER),
                                      CAST("MOIS_PAIEMENT"  AS INTEGER),
                                      CAST("JOUR_PAIEMENT"  AS INTEGER))
                       ELSE NULL
                   END AS date_paiement,
                   CAST("FRAIS_REEL_ASSURE" AS NUMERIC(12,2)) AS frais_reel_assure,
                   CAST("MONTANT_SECU"      AS NUMERIC(12,2)) AS montant_secu,
                   CAST("MONTANT_REMBOURSE" AS NUMERIC(12,2)) AS montant_rembourse
            FROM bronze.prestations_sante
        ),
        valides AS (
            SELECT * FROM typed
            WHERE num_sinistre              IS NOT NULL
              AND num_adhesion              IS NOT NULL
              AND num_beneficiaire          IS NOT NULL
              AND num_beneficiaire_sinistre IS NOT NULL
              AND date_debut_soins          IS NOT NULL
              AND date_paiement             IS NOT NULL
              AND date_debut_soins          <= CURRENT_DATE
              AND date_paiement             <= CURRENT_DATE
              AND date_paiement             >= date_debut_soins
              AND frais_reel_assure         >= 0
              AND montant_secu              >= 0
              AND montant_rembourse         >= 0
        )
        SELECT DISTINCT
               num_sinistre, num_adhesion, acte, designation_acte, libelle_bareme,
               num_beneficiaire, num_beneficiaire_sinistre, date_debut_soins,
               date_paiement, frais_reel_assure, montant_secu, montant_rembourse
        FROM valides;
    """),

    ("rejets_prestations", """
        DROP TABLE IF EXISTS silver.rejets_prestations;
        CREATE TABLE silver.rejets_prestations AS
        WITH source AS (
            SELECT ROW_NUMBER() OVER ()             AS ligne_source,
                   "NUM_SINISTRE",
                   "NUM_ADHESION",
                   "NUM_BENEFICIAIRE",
                   "NUM_BENEFICIAIRE_SINISTRE",
                   CAST("FRAIS_REEL_ASSURE" AS NUMERIC(12,2)) AS frais_reel_assure,
                   CAST("MONTANT_SECU"      AS NUMERIC(12,2)) AS montant_secu,
                   CAST("MONTANT_REMBOURSE" AS NUMERIC(12,2)) AS montant_rembourse,
                   CASE
                       WHEN CAST("ANNEE_DEBUT_SOINS" AS INTEGER) BETWEEN 1900 AND 2099
                        AND CAST("MOIS_DEBUT_SOINS"  AS INTEGER) BETWEEN 1 AND 12
                        AND CAST("JOUR_DEBUT_SOINS"  AS INTEGER) BETWEEN 1 AND 31
                       THEN MAKE_DATE(CAST("ANNEE_DEBUT_SOINS" AS INTEGER),
                                      CAST("MOIS_DEBUT_SOINS"  AS INTEGER),
                                      CAST("JOUR_DEBUT_SOINS"  AS INTEGER))
                       ELSE NULL
                   END AS date_debut_soins,
                   CASE
                       WHEN CAST("ANNEE_PAIEMENT" AS INTEGER) BETWEEN 1900 AND 2099
                        AND CAST("MOIS_PAIEMENT"  AS INTEGER) BETWEEN 1 AND 12
                        AND CAST("JOUR_PAIEMENT"  AS INTEGER) BETWEEN 1 AND 31
                       THEN MAKE_DATE(CAST("ANNEE_PAIEMENT" AS INTEGER),
                                      CAST("MOIS_PAIEMENT"  AS INTEGER),
                                      CAST("JOUR_PAIEMENT"  AS INTEGER))
                       ELSE NULL
                   END AS date_paiement
            FROM bronze.prestations_sante
        ),
        detection AS (
            SELECT ligne_source,
                   CASE
                       WHEN "NUM_SINISTRE"              IS NULL THEN 'NUM_SINISTRE manquant'
                       WHEN "NUM_ADHESION"              IS NULL THEN 'NUM_ADHESION manquant'
                       WHEN "NUM_BENEFICIAIRE"          IS NULL THEN 'NUM_BENEFICIAIRE manquant'
                       WHEN "NUM_BENEFICIAIRE_SINISTRE" IS NULL THEN 'NUM_BENEFICIAIRE_SINISTRE manquant'
                       WHEN date_debut_soins            IS NULL THEN 'Date debut soins invalide'
                       WHEN date_paiement               IS NULL THEN 'Date paiement invalide'
                       WHEN date_debut_soins > CURRENT_DATE     THEN 'Date debut soins dans le futur : ' || date_debut_soins::TEXT
                       WHEN date_paiement    > CURRENT_DATE     THEN 'Date paiement dans le futur : '    || date_paiement::TEXT
                       WHEN date_paiement < date_debut_soins    THEN 'Paiement anterieur aux soins'
                       WHEN frais_reel_assure < 0               THEN 'FRAIS_REEL_ASSURE negatif : ' || frais_reel_assure::TEXT
                       WHEN montant_secu      < 0               THEN 'MONTANT_SECU negatif : '      || montant_secu::TEXT
                       WHEN montant_rembourse < 0               THEN 'MONTANT_REMBOURSE negatif : ' || montant_rembourse::TEXT
                       ELSE NULL
                   END AS raison_rejet
            FROM source
        )
        SELECT ligne_source::TEXT, raison_rejet, CURRENT_TIMESTAMP AS date_rejet
        FROM detection WHERE raison_rejet IS NOT NULL;
    """),
]


# ─────────────────────────────────────────────
# EXÉCUTION
# ─────────────────────────────────────────────

def run():
    print(f"\n{'='*55}")
    print(f"  SILVER -- demarrage {datetime.now().strftime('%H:%M:%S')}")
    print(f"{'='*55}\n")

    conn = psycopg2.connect(**DB_CONFIG)
    conn.autocommit = True
    cur = conn.cursor()

    cur.execute("CREATE SCHEMA IF NOT EXISTS silver;")
    print("  [OK] Schema silver pret\n")

    ok = 0
    ko = 0
    for name, query in MODELS:
        try:
            cur.execute(query)
            cur.execute(f"SELECT COUNT(*) FROM silver.{name};")
            count = cur.fetchone()[0]
            print(f"  [OK] {name:<35} {count:>8} lignes")
            ok += 1
        except Exception as e:
            print(f"  [!!] {name:<35} ERREUR : {e}")
            ko += 1

    cur.close()
    conn.close()

    print(f"\n{'='*55}")
    print(f"  Termine : {ok} tables OK  |  {ko} erreurs")
    print(f"{'='*55}\n")


if __name__ == "__main__":
    run()
