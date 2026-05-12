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
    num_beneficiaire AS b_id,
    MIN(date_naissance) AS date_naissance,
    MAX(sexe) AS sexe,
    MAX(situation) AS situation
FROM silver.adhesion_clean
WHERE num_beneficiaire IS NOT NULL
GROUP BY num_beneficiaire;

ALTER TABLE gold.beneficiaire_dim
ADD CONSTRAINT pk_beneficiaire_dim PRIMARY KEY (b_id);

/* Table adresse_dim */
