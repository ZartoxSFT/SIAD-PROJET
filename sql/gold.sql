/* Gold layer entrypoint.

   The gold layer is now rebuilt table by table. Keep this file in sync with the
   individual scripts under sql/gold/ when a table is validated against BI_SIAD.
*/

DROP SCHEMA IF EXISTS gold CASCADE;
CREATE SCHEMA gold;

/* gold.age_dim */
CREATE TABLE gold.age_dim AS
SELECT
    age AS age_id,
    CASE
        WHEN age BETWEEN 0 AND 2 THEN 'Nourrisson'
        WHEN age BETWEEN 3 AND 11 THEN 'Enfant'
        WHEN age BETWEEN 12 AND 14 THEN 'Pré-adolescent'
        WHEN age BETWEEN 15 AND 17 THEN 'Adolescent'
        WHEN age BETWEEN 18 AND 25 THEN 'Jeune adulte'
        WHEN age BETWEEN 26 AND 59 THEN 'Adulte'
        WHEN age >= 60 THEN 'Senior'
    END AS gp_age
FROM generate_series(0, 111) AS age;

ALTER TABLE gold.age_dim
ADD CONSTRAINT pk_age_dim PRIMARY KEY (age_id);

/* gold.temps_dim */
CREATE TABLE gold.temps_dim AS
SELECT
    d::date AS date_id,
    EXTRACT(YEAR FROM d)::int AS annee,
    ('T' || EXTRACT(QUARTER FROM d)::int)::varchar AS trimestre,
    TO_CHAR(d, 'TMMonth')::varchar AS mois,
    CASE
        WHEN EXTRACT(MONTH FROM d)::int IN (12, 1, 2) THEN 'Hiver'
        WHEN EXTRACT(MONTH FROM d)::int IN (3, 4, 5) THEN 'Printemps'
        WHEN EXTRACT(MONTH FROM d)::int IN (6, 7, 8) THEN 'Été'
        WHEN EXTRACT(MONTH FROM d)::int IN (9, 10, 11) THEN 'Automne'
    END::varchar AS saison,
    EXTRACT(DAY FROM d)::int AS num_jour_mois,
    TO_CHAR(d, 'TMDay')::varchar AS jour
FROM generate_series(
    DATE '2009-01-01',
    DATE '2013-01-04',
    INTERVAL '1 day'
) AS d;

ALTER TABLE gold.temps_dim
ADD CONSTRAINT pk_temps_dim PRIMARY KEY (date_id);

/* gold.adresse_dim */
CREATE TABLE gold.adresse_dim AS
WITH cleaned AS (
    SELECT DISTINCT
        code_postal::integer AS cp,
        CASE
            WHEN SUBSTRING(code_postal, 1, 2) IN ('97', '98') THEN SUBSTRING(code_postal, 1, 3)
            ELSE SUBSTRING(code_postal, 1, 2)
        END AS code_departement
    FROM silver.silver_adhesion
    WHERE code_postal IS NOT NULL
      AND code_postal ~ '^\d{1,5}$'
),

joined AS (
    SELECT
        c.cp,
        d.nom_departement AS departement,
        d.nom_region AS region
    FROM cleaned c
    LEFT JOIN silver.silver_dept_region d
        ON c.code_departement = d.code_departement
)

SELECT
    cp,
    departement::varchar AS departement,
    region::varchar AS region
FROM joined;

ALTER TABLE gold.adresse_dim
ADD CONSTRAINT pk_adresse_dim PRIMARY KEY (cp);

/* gold.acte_dim */
CREATE TABLE gold.acte_dim AS
WITH actes_source AS (
    SELECT
        acte,
        designation_acte
    FROM silver.silver_prestations
    WHERE acte IS NOT NULL
      AND TRIM(acte) <> ''

    UNION ALL

    SELECT
        acte_source AS acte,
        designation_acte_source AS designation_acte
    FROM silver.rejets_prestations
    WHERE acte_source IS NOT NULL
      AND TRIM(acte_source) <> ''
),

deduped AS (
    SELECT DISTINCT ON (acte)
        acte,
        designation_acte
    FROM actes_source
    ORDER BY acte, designation_acte
)

SELECT
    acte::varchar AS acte,
    designation_acte::varchar AS designation_acte,
    CASE
        WHEN acte IN ('PH1', 'PH2', 'PH4', 'PH49', 'PH7', 'PH8', 'PH9', 'UPH') THEN 'Pharmacie'
        WHEN acte IN ('C', 'CA', 'CCA', 'CH', 'CNP', 'CS', 'CSF', 'CSH', 'CSNP', 'CZ', 'V', 'VF', 'VNP', 'VS', 'VSCA', 'VU') THEN 'Consultation'
        WHEN acte IN ('B', 'BH', 'P', 'PB', 'PBH') THEN 'Biologie'
        WHEN acte IN ('AMK', 'AMKH', 'IDMK') THEN 'Kinésithérapie'
        WHEN acte IN ('ATMD', 'BDC', 'CD', 'CSD', 'D', 'DC', 'HND', 'KCD', 'KCDH', 'KD', 'MAJDD', 'MAJND', 'MCSD', 'MPCD', 'MPJD', 'ORT', 'SC', 'SPR', 'ZD') THEN 'Dentaire'
        WHEN acte IN ('ADE', 'ADI', 'ATM', 'ATMB', 'ATMCA', 'ATMKB', 'ATMNP', 'ATMZ', 'CSZ', 'HNZ', 'KE', 'KEH', 'KZ', 'MAJDZ', 'MAJNZ', 'MCSZ', 'MPCZ', 'PASZ', 'Z2', 'Z2CA', 'Z2H', 'Z2Z') THEN 'Radiologie'
        WHEN acte IN ('LEN', 'LENR', 'OPT') THEN 'Optique'
        WHEN acte IN ('AMI', 'AMIB', 'AMIH', 'IDI', 'MMI', 'PAN') THEN 'Soins infirmiers'
        WHEN acte IN ('AMO', 'KMO') THEN 'Orthophonie'
        WHEN acte = 'AMY' THEN 'Orthoptie'
        WHEN acte IN ('AREH', 'ATMH', 'CNPH', 'ETRH', 'FJH', 'FJHP', 'FPEH', 'HOP', 'HOPJ', 'HOPN', 'KCH', 'KH', 'MAJDH', 'MAJNH', 'PASH', 'PH', 'SFH', 'SHOL', 'SMU') THEN 'Hospitalisation'
        WHEN acte = 'ATP' THEN 'Transport'
        WHEN acte IN ('AAR', 'ARO', 'MAC', 'MAD') THEN 'Appareillage médical'
        WHEN acte IN ('NAIS', 'SF') THEN 'Sage-femme / maternité'
        ELSE 'Autre'
    END::varchar AS categ_acte
FROM deduped;

ALTER TABLE gold.acte_dim
ADD CONSTRAINT pk_acte_dim PRIMARY KEY (acte);

/* gold.contrat_dim */
CREATE TABLE gold.contrat_dim AS
WITH adhesion AS (
    SELECT
        CONCAT(num_adhesion, '_', num_beneficiaire_unique, '_', exercice_paiement) AS c_id,
        CASE
            WHEN formule = 'TM+   specifique' THEN 'TM+ specifique'
            ELSE formule
        END AS formule,
        CASE
            WHEN formule = 'Confort' THEN 'Confort'
            WHEN formule = 'Confort specifique' THEN 'Confort spécifique'
            WHEN formule = 'Privilege' THEN 'Privilège'
            WHEN formule = 'Privilege specifique' THEN 'Privilège spécifique'
            WHEN formule = 'TM+' THEN 'TM+'
            WHEN formule = 'TM+   specifique' THEN 'TM+ spécifique'
            WHEN formule = 'TM+ specifique' THEN 'TM+ spécifique'
            ELSE formule
        END AS categ_formule,
        type_beneficiaire,
        code_profession
    FROM silver.silver_adhesion
    WHERE num_adhesion IS NOT NULL
      AND num_beneficiaire_unique IS NOT NULL
      AND exercice_paiement IS NOT NULL
)

SELECT
    a.c_id::varchar AS c_id,
    a.formule::varchar AS formule,
    a.categ_formule::varchar AS categ_formule,
    a.type_beneficiaire::varchar AS type_beneficiaire,
    c.categorie::varchar AS categ_profession,
    c.famille_metier::varchar AS famille_profession,
    c.intitule::varchar AS libelle_profession
FROM adhesion a
LEFT JOIN silver.silver_classification_cnn c
    ON a.code_profession = c.code_profession;

ALTER TABLE gold.contrat_dim
ADD CONSTRAINT pk_contrat_dim PRIMARY KEY (c_id);

/* gold.beneficiaire_dim */
CREATE TABLE gold.beneficiaire_dim AS
WITH cleaned AS (
    SELECT DISTINCT ON (num_beneficiaire)
        num_beneficiaire AS b_id,
        sexe,
        CASE
            WHEN regime_social = 'A' THEN 'Agricole'
            WHEN regime_social = 'G' THEN 'General'
            WHEN regime_social IN ('D', 'L') THEN 'Spécial'
            ELSE regime_social
        END AS regime_social
    FROM silver.silver_beneficiaire
    WHERE num_beneficiaire IS NOT NULL
    ORDER BY num_beneficiaire
)

SELECT
    b_id,
    CASE
        WHEN b_id = 17718 THEN 'Femme'
        ELSE sexe
    END::varchar AS sexe,
    regime_social::varchar AS regime_social
FROM cleaned;

ALTER TABLE gold.beneficiaire_dim
ADD CONSTRAINT pk_beneficiaire_dim PRIMARY KEY (b_id);
