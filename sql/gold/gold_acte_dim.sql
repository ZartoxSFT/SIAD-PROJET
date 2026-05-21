DROP TABLE IF EXISTS gold.acte_dim CASCADE;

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
