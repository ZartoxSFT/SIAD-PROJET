/* Table temps_dim*/
CREATE TABLE IF NOT EXISTS gold.temps_dim AS
SELECT
    d::date AS date_id,
    EXTRACT(DAY FROM d)::int AS jour,
    EXTRACT(MONTH FROM d)::int AS mois,
    TO_CHAR(d, 'TMMonth') AS nom_mois,
    EXTRACT(YEAR FROM d)::int AS annee,
    EXTRACT(QUARTER FROM d)::int AS trimestre
FROM generate_series(
    DATE '2009-01-01',
    DATE '2012-12-31',
    INTERVAL '1 day'
) AS d;

ALTER TABLE gold.temps_dim
ADD CONSTRAINT pk_temps_dim PRIMARY KEY (date_id);

/* Table beneficiaire_dim */
CREATE TABLE IF NOT EXISTS gold.beneficiaire_dim AS
SELECT
    b.num_beneficiaire AS b_id,
    MIN(a.date_naissance_beneficiaire) AS date_naissance,
    MAX(b.sexe) AS sexe,
    MAX(b.regime_social) AS situation
FROM silver.silver_beneficiaire b
LEFT JOIN silver.silver_adhesion a
    ON b.num_beneficiaire = a.num_beneficiaire
WHERE b.num_beneficiaire IS NOT NULL
GROUP BY b.num_beneficiaire;

ALTER TABLE gold.beneficiaire_dim
ADD CONSTRAINT pk_beneficiaire_dim PRIMARY KEY (b_id);

/* Table adresse_dim */
CREATE TABLE IF NOT EXISTS gold.adresse_dim AS
SELECT
    a.code_postal AS cp,
    NULL::text AS ville,
    MAX(d.nom_departement) AS departement,
    MAX(d.nom_region) AS region
FROM silver.silver_adhesion a
LEFT JOIN silver.silver_dept_region d
    ON LEFT(a.code_postal, 2) = d.code_departement
WHERE a.code_postal IS NOT NULL
  AND a.code_postal <> '0'
GROUP BY a.code_postal;

ALTER TABLE gold.adresse_dim
ADD CONSTRAINT pk_adresse_dim PRIMARY KEY (cp);

/* Table age_dim */
DROP TABLE IF EXISTS gold.age_dim CASCADE;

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
        ELSE 'Invalide'
    END AS tranche_age
FROM generate_series(0, 110) AS age;

ALTER TABLE gold.age_dim
ADD CONSTRAINT pk_age_dim PRIMARY KEY (age_id); 

/* Table contrat_dim */
DROP TABLE IF EXISTS gold.contrat_dim CASCADE;

CREATE TABLE gold.contrat_dim AS
SELECT
    CONCAT(
        num_adhesion, '_',
        num_beneficiaire, '_',
        exercice_paiement
    ) AS c_id,

    num_adhesion,
    num_beneficiaire AS b_id,
    exercice_paiement AS annee,
    SUM(primes_acquises)::numeric AS prime_acquise,
    NULL::numeric AS cotisation

FROM silver.silver_adhesion
WHERE num_adhesion IS NOT NULL
  AND num_beneficiaire IS NOT NULL
  AND exercice_paiement IS NOT NULL
GROUP BY num_adhesion, num_beneficiaire, exercice_paiement;

ALTER TABLE gold.contrat_dim
ADD CONSTRAINT pk_contrat_dim PRIMARY KEY (c_id);

/* Table acte_dim */
DROP TABLE IF EXISTS gold.acte_dim CASCADE;

CREATE TABLE gold.acte_dim AS
SELECT
    ROW_NUMBER() OVER (ORDER BY acte) AS acte_id,
    acte
FROM (
    SELECT DISTINCT acte
    FROM silver.silver_prestations
    WHERE acte IS NOT NULL
      AND TRIM(acte) <> ''
) actes;

ALTER TABLE gold.acte_dim
ADD CONSTRAINT pk_acte_dim PRIMARY KEY (acte_id);

ALTER TABLE gold.acte_dim
ADD CONSTRAINT uq_acte_dim_acte UNIQUE (acte);

/* Table sinistre_fact */
DROP TABLE IF EXISTS gold.sinistre_fact CASCADE;

CREATE TABLE gold.sinistre_fact AS
WITH premiere_adhesion AS (
    SELECT
        num_adhesion,
        MIN(exercice_paiement) AS premiere_annee
    FROM silver.silver_adhesion
    GROUP BY num_adhesion
),
adhesion_contrat AS (
    SELECT
        num_adhesion,
        num_beneficiaire,
        exercice_paiement,
        MAX(code_postal) AS code_postal
    FROM silver.silver_adhesion
    GROUP BY num_adhesion, num_beneficiaire, exercice_paiement
)

SELECT

    -- Clés dimensions
    ROW_NUMBER() OVER (
        ORDER BY
            p.num_sinistre,
            p.num_adhesion,
            p.num_beneficiaire,
            p.date_debut_soins,
            p.acte
    ) AS sinistre_fact_id,

    p.num_sinistre AS sinistre_id,

    p.date_debut_soins AS date_id,

    p.num_beneficiaire AS b_id,

    adh.code_postal AS cp,

    age_calc.age AS age_id,

    CONCAT(
        p.num_adhesion, '_',
        p.num_beneficiaire, '_',
        EXTRACT(YEAR FROM p.date_debut_soins)
    ) AS c_id,

    a.acte_id,

    -- Mesures
    p.frais_reel_assure AS frais_reel,

    p.montant_secu,

    p.montant_rembourse,

    -- Température moyenne
    (
        (
            m.temp_min +
            m.temp_max
        ) / 2
    ) AS temperature,

    -- Ancienneté contrat
    (
        EXTRACT(YEAR FROM p.date_debut_soins)::int
        - pa.premiere_annee
    ) AS anciennete

FROM silver.silver_prestations p

LEFT JOIN adhesion_contrat adh
    ON p.num_adhesion = adh.num_adhesion
   AND p.num_beneficiaire = adh.num_beneficiaire
   AND EXTRACT(YEAR FROM p.date_debut_soins)::int = adh.exercice_paiement

-- Beneficiaire
LEFT JOIN gold.beneficiaire_dim b
    ON p.num_beneficiaire = b.b_id

-- Adresse
LEFT JOIN gold.adresse_dim ad
    ON adh.code_postal = ad.cp

-- Acte
LEFT JOIN gold.acte_dim a
    ON p.acte = a.acte

-- Calcul âge
LEFT JOIN gold.beneficiaire_dim bd
    ON p.num_beneficiaire = bd.b_id

LEFT JOIN LATERAL (
    SELECT
        EXTRACT(YEAR FROM p.date_debut_soins)::int
        - EXTRACT(YEAR FROM bd.date_naissance)::int AS age
) age_calc ON TRUE

-- Ancienneté
LEFT JOIN premiere_adhesion pa
    ON p.num_adhesion = pa.num_adhesion

-- Météo
LEFT JOIN silver.silver_meteo m
    ON p.date_debut_soins = m.date_meteo
   AND LEFT(adh.code_postal, 2) = m.code_departement;

ALTER TABLE gold.sinistre_fact
ADD CONSTRAINT pk_sinistre_fact PRIMARY KEY (sinistre_fact_id);
