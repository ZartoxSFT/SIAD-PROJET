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

/* gold.sinistre_fact + gold.rejets_sinistre_fact */
CREATE TABLE gold.sinistre_fact AS
WITH adhesion_dedup AS (
    SELECT DISTINCT ON (num_adhesion, num_beneficiaire_unique, exercice_paiement)
        num_adhesion, num_beneficiaire_unique,
        exercice_paiement, code_postal, date_naissance_beneficiaire
    FROM silver.silver_adhesion
    ORDER BY num_adhesion, num_beneficiaire_unique, exercice_paiement
),
anciennete_base AS (
    SELECT num_adhesion, num_beneficiaire_unique, MIN(exercice_paiement) AS premiere_annee_adhesion
    FROM silver.silver_adhesion
    GROUP BY num_adhesion, num_beneficiaire_unique
),
base AS (
    SELECT
        p.num_sinistre, p.num_beneficiaire_sinistre, p.acte,
        p.date_soins, p.date_remboursement,
        p.frais_reel_assure, p.montant_secu, p.montant_rembourse,
        p.num_adhesion,
        a.code_postal, a.date_naissance_beneficiaire,
        a.num_beneficiaire_unique, a.exercice_paiement,
        CASE WHEN a.num_adhesion IS NOT NULL THEN
            CONCAT(p.num_adhesion::text, '_', a.num_beneficiaire_unique, '_', a.exercice_paiement::text)
        END AS c_id,
        CASE WHEN a.code_postal IS NOT NULL AND a.code_postal ~ '^[0-9]{1,5}$' THEN
            CASE WHEN SUBSTRING(a.code_postal,1,2) IN ('97','98') THEN SUBSTRING(a.code_postal,1,3)
                 ELSE SUBSTRING(a.code_postal,1,2) END
        END AS code_dep,
        CASE WHEN a.date_naissance_beneficiaire IS NOT NULL AND p.date_soins IS NOT NULL THEN
            EXTRACT(YEAR FROM AGE(p.date_soins, a.date_naissance_beneficiaire))::integer
        END AS age_id
    FROM silver.silver_prestations p
    LEFT JOIN adhesion_dedup a
        ON  p.num_adhesion                   = a.num_adhesion
        AND p.num_beneficiaire_sinistre::text = a.num_beneficiaire_unique
        AND p.date_soins IS NOT NULL
        AND EXTRACT(YEAR FROM p.date_soins)::int = a.exercice_paiement
),
enriched AS (
    SELECT b.*,
        CASE WHEN b.exercice_paiement IS NOT NULL AND an.premiere_annee_adhesion IS NOT NULL THEN
            b.exercice_paiement - an.premiere_annee_adhesion END AS anciennete,
        m.temperature,
        bd.b_id AS dim_b_id,
        ad.cp   AS dim_cp
    FROM base b
    LEFT JOIN anciennete_base an ON b.num_adhesion = an.num_adhesion AND b.num_beneficiaire_unique = an.num_beneficiaire_unique
    LEFT JOIN silver.silver_meteo m ON b.code_dep = m.code_departement AND b.date_soins = m.date_meteo
    LEFT JOIN gold.beneficiaire_dim bd ON b.num_beneficiaire_sinistre = bd.b_id
    LEFT JOIN gold.adresse_dim ad
        ON b.code_postal IS NOT NULL AND b.code_postal ~ '^[0-9]{1,5}$' AND b.code_postal::integer = ad.cp
),
classified AS (
    SELECT *, CASE
        WHEN date_soins IS NULL OR date_remboursement IS NULL       THEN 'date invalide'
        WHEN frais_reel_assure IS NULL OR montant_rembourse IS NULL  THEN 'montant nul invalide'
        WHEN c_id IS NULL                                            THEN 'contrat introuvable'
        WHEN dim_b_id IS NULL                                        THEN 'beneficiaire introuvable'
        WHEN dim_cp IS NULL                                          THEN 'adresse introuvable'
        WHEN age_id IS NULL OR age_id < 0 OR age_id > 111           THEN 'age invalide'
        WHEN temperature IS NULL                                     THEN 'meteo introuvable'
        WHEN frais_reel_assure < 0 OR montant_secu < 0 OR montant_rembourse < 0 THEN 'montant negatif'
        ELSE NULL
    END AS motif_rejet
    FROM enriched
)
SELECT
    num_sinistre,
    num_beneficiaire_sinistre::integer  AS b_id,
    code_postal::integer                AS cp,
    age_id,
    acte::varchar,
    c_id::varchar,
    date_soins,
    date_remboursement                  AS date_remboursements,
    temperature::numeric,
    anciennete::integer,
    frais_reel_assure::numeric          AS frais_reel,
    montant_secu::numeric,
    montant_rembourse::numeric
FROM classified
WHERE motif_rejet IS NULL;

ALTER TABLE gold.sinistre_fact
ADD CONSTRAINT fk_sinistre_beneficiaire  FOREIGN KEY (b_id)              REFERENCES gold.beneficiaire_dim (b_id),
ADD CONSTRAINT fk_sinistre_adresse       FOREIGN KEY (cp)                REFERENCES gold.adresse_dim (cp),
ADD CONSTRAINT fk_sinistre_age           FOREIGN KEY (age_id)            REFERENCES gold.age_dim (age_id),
ADD CONSTRAINT fk_sinistre_acte          FOREIGN KEY (acte)              REFERENCES gold.acte_dim (acte),
ADD CONSTRAINT fk_sinistre_contrat       FOREIGN KEY (c_id)              REFERENCES gold.contrat_dim (c_id),
ADD CONSTRAINT fk_sinistre_date_soins    FOREIGN KEY (date_soins)        REFERENCES gold.temps_dim (date_id),
ADD CONSTRAINT fk_sinistre_date_remb     FOREIGN KEY (date_remboursements) REFERENCES gold.temps_dim (date_id);

CREATE TABLE gold.rejets_sinistre_fact AS
WITH adhesion_dedup AS (
    SELECT DISTINCT ON (num_adhesion, num_beneficiaire_unique, exercice_paiement)
        num_adhesion, num_beneficiaire_unique,
        exercice_paiement, code_postal, date_naissance_beneficiaire
    FROM silver.silver_adhesion
    ORDER BY num_adhesion, num_beneficiaire_unique, exercice_paiement
),
base AS (
    SELECT
        p.num_sinistre, p.num_beneficiaire_sinistre, p.num_adhesion,
        p.acte, p.date_soins, p.date_remboursement,
        p.frais_reel_assure, p.montant_secu, p.montant_rembourse,
        a.code_postal, a.date_naissance_beneficiaire,
        a.num_beneficiaire_unique, a.exercice_paiement,
        CASE WHEN a.num_adhesion IS NOT NULL THEN
            CONCAT(p.num_adhesion::text, '_', a.num_beneficiaire_unique, '_', a.exercice_paiement::text)
        END AS c_id,
        CASE WHEN a.code_postal IS NOT NULL AND a.code_postal ~ '^[0-9]{1,5}$' THEN
            CASE WHEN SUBSTRING(a.code_postal,1,2) IN ('97','98') THEN SUBSTRING(a.code_postal,1,3)
                 ELSE SUBSTRING(a.code_postal,1,2) END
        END AS code_dep,
        CASE WHEN a.date_naissance_beneficiaire IS NOT NULL AND p.date_soins IS NOT NULL THEN
            EXTRACT(YEAR FROM AGE(p.date_soins, a.date_naissance_beneficiaire))::integer
        END AS age_id
    FROM silver.silver_prestations p
    LEFT JOIN adhesion_dedup a
        ON  p.num_adhesion                   = a.num_adhesion
        AND p.num_beneficiaire_sinistre::text = a.num_beneficiaire_unique
        AND p.date_soins IS NOT NULL
        AND EXTRACT(YEAR FROM p.date_soins)::int = a.exercice_paiement
),
enriched AS (
    SELECT b.*,
        m.temperature,
        bd.b_id AS dim_b_id,
        ad.cp   AS dim_cp
    FROM base b
    LEFT JOIN silver.silver_meteo m ON b.code_dep = m.code_departement AND b.date_soins = m.date_meteo
    LEFT JOIN gold.beneficiaire_dim bd ON b.num_beneficiaire_sinistre = bd.b_id
    LEFT JOIN gold.adresse_dim ad
        ON b.code_postal IS NOT NULL AND b.code_postal ~ '^[0-9]{1,5}$' AND b.code_postal::integer = ad.cp
),
classified AS (
    SELECT *, CASE
        WHEN date_soins IS NULL OR date_remboursement IS NULL       THEN 'date invalide'
        WHEN frais_reel_assure IS NULL OR montant_rembourse IS NULL  THEN 'montant nul invalide'
        WHEN c_id IS NULL                                            THEN 'contrat introuvable'
        WHEN dim_b_id IS NULL                                        THEN 'beneficiaire introuvable'
        WHEN dim_cp IS NULL                                          THEN 'adresse introuvable'
        WHEN age_id IS NULL OR age_id < 0 OR age_id > 111           THEN 'age invalide'
        WHEN temperature IS NULL                                     THEN 'meteo introuvable'
        WHEN frais_reel_assure < 0 OR montant_secu < 0 OR montant_rembourse < 0 THEN 'montant negatif'
        ELSE NULL
    END AS motif_rejet
    FROM enriched
)
SELECT
    num_sinistre,
    num_adhesion,
    num_beneficiaire_sinistre,
    acte,
    date_soins,
    date_remboursement,
    frais_reel_assure,
    montant_secu,
    montant_rembourse,
    motif_rejet,
    NOW()::timestamp AS date_rejet
FROM classified
WHERE motif_rejet IS NOT NULL;

/* KPI views */
CREATE OR REPLACE VIEW gold.kpi_global AS
SELECT
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT b_id)::bigint AS nb_beneficiaires,
    COUNT(DISTINCT c_id)::bigint AS nb_contrats,
    COUNT(DISTINCT acte)::bigint AS nb_actes,
    SUM(frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(montant_secu)::numeric(18, 2) AS montant_secu_total,
    SUM(montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    SUM(frais_reel - montant_secu - montant_rembourse)::numeric(18, 2) AS reste_a_charge_total,
    ROUND((SUM(montant_secu + montant_rembourse) / NULLIF(SUM(frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct,
    ROUND((SUM(montant_rembourse) / NULLIF(SUM(frais_reel), 0)) * 100, 2) AS taux_remboursement_mutuelle_pct,
    ROUND(AVG(date_remboursements - date_soins), 2) AS delai_remboursement_moyen_jours
FROM gold.sinistre_fact;

CREATE OR REPLACE VIEW gold.kpi_annuel AS
SELECT
    t.annee,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_secu)::numeric(18, 2) AS montant_secu_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    SUM(f.frais_reel - f.montant_secu - f.montant_rembourse)::numeric(18, 2) AS reste_a_charge_total,
    ROUND((SUM(f.montant_secu + f.montant_rembourse) / NULLIF(SUM(f.frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct,
    ROUND(AVG(f.date_remboursements - f.date_soins), 2) AS delai_remboursement_moyen_jours
FROM gold.sinistre_fact f
JOIN gold.temps_dim t
    ON f.date_soins = t.date_id
GROUP BY t.annee;

CREATE OR REPLACE VIEW gold.kpi_region AS
SELECT
    COALESCE(a.region, 'Non renseigne') AS region,
    COALESCE(a.departement, 'Non renseigne') AS departement,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    SUM(f.frais_reel - f.montant_secu - f.montant_rembourse)::numeric(18, 2) AS reste_a_charge_total,
    ROUND((SUM(f.montant_secu + f.montant_rembourse) / NULLIF(SUM(f.frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct
FROM gold.sinistre_fact f
JOIN gold.adresse_dim a
    ON f.cp = a.cp
GROUP BY COALESCE(a.region, 'Non renseigne'), COALESCE(a.departement, 'Non renseigne');

CREATE OR REPLACE VIEW gold.kpi_acte AS
SELECT
    a.categ_acte,
    a.acte,
    a.designation_acte,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    ROUND(AVG(f.frais_reel), 2) AS frais_reel_moyen,
    ROUND(AVG(f.montant_rembourse), 2) AS montant_rembourse_moyen
FROM gold.sinistre_fact f
JOIN gold.acte_dim a
    ON f.acte = a.acte
GROUP BY a.categ_acte, a.acte, a.designation_acte;

CREATE OR REPLACE VIEW gold.kpi_contrat AS
SELECT
    c.formule,
    c.categ_formule,
    c.type_beneficiaire,
    COALESCE(c.categ_profession, 'Non renseigne') AS categ_profession,
    COALESCE(c.famille_profession, 'Non renseigne') AS famille_profession,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    COUNT(DISTINCT f.c_id)::bigint AS nb_contrats,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    ROUND((SUM(f.montant_secu + f.montant_rembourse) / NULLIF(SUM(f.frais_reel), 0)) * 100, 2) AS taux_prise_en_charge_pct
FROM gold.sinistre_fact f
JOIN gold.contrat_dim c
    ON f.c_id = c.c_id
GROUP BY c.formule, c.categ_formule, c.type_beneficiaire,
         COALESCE(c.categ_profession, 'Non renseigne'),
         COALESCE(c.famille_profession, 'Non renseigne');

CREATE OR REPLACE VIEW gold.kpi_age AS
SELECT
    a.gp_age,
    f.age_id,
    COUNT(*)::bigint AS nb_sinistres,
    COUNT(DISTINCT f.b_id)::bigint AS nb_beneficiaires,
    SUM(f.frais_reel)::numeric(18, 2) AS frais_reel_total,
    SUM(f.montant_rembourse)::numeric(18, 2) AS montant_rembourse_total,
    ROUND(AVG(f.frais_reel), 2) AS frais_reel_moyen
FROM gold.sinistre_fact f
JOIN gold.age_dim a
    ON f.age_id = a.age_id
GROUP BY a.gp_age, f.age_id;

CREATE OR REPLACE VIEW gold.kpi_rejets AS
WITH volumes AS (
    SELECT COUNT(*)::numeric AS total_lignes
    FROM (
        SELECT num_sinistre FROM gold.sinistre_fact
        UNION ALL
        SELECT num_sinistre FROM gold.rejets_sinistre_fact
    ) all_rows
)
SELECT
    r.motif_rejet,
    COUNT(*)::bigint AS nb_rejets,
    ROUND((COUNT(*)::numeric / NULLIF(v.total_lignes, 0)) * 100, 2) AS taux_rejet_pct
FROM gold.rejets_sinistre_fact r
CROSS JOIN volumes v
GROUP BY r.motif_rejet, v.total_lignes;
