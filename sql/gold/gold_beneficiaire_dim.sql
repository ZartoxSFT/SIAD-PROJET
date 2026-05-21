DROP TABLE IF EXISTS gold.beneficiaire_dim CASCADE;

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
