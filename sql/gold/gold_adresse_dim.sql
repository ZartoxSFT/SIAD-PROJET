DROP TABLE IF EXISTS gold.adresse_dim CASCADE;

CREATE TABLE gold.adresse_dim AS
WITH cleaned AS (
    SELECT DISTINCT
        code_postal::integer AS cp,
        CASE
            WHEN code_postal = '00000' THEN '988'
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
