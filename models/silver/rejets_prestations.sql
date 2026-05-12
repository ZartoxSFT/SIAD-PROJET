{{
    config(
        materialized = 'table',
        schema       = 'silver'
    )
}}

WITH source AS (
    SELECT
        ROW_NUMBER() OVER () AS ligne_source,
        NUM_SINISTRE,
        NUM_ADHESION,
        ACTE,
        NUM_BENEFICIAIRE,
        NUM_BENEFICIAIRE_SINISTRE,
        JOUR_DEBUT_SOINS,
        MOIS_DEBUT_SOINS,
        ANNEE_DEBUT_SOINS,
        JOUR_PAIEMENT,
        MOIS_PAIEMENT,
        ANNEE_PAIEMENT,
        FRAIS_REEL_ASSURE,
        MONTANT_SECU,
        MONTANT_REMBOURSE
    FROM {{ source('bronze', 'prestations_sante') }}
),

typed AS (
    SELECT
        ligne_source,
        NUM_SINISTRE,
        NUM_ADHESION,
        NUM_BENEFICIAIRE,
        NUM_BENEFICIAIRE_SINISTRE,
        CAST(FRAIS_REEL_ASSURE AS NUMERIC(12, 2)) AS frais_reel_assure,
        CAST(MONTANT_SECU      AS NUMERIC(12, 2)) AS montant_secu,
        CAST(MONTANT_REMBOURSE AS NUMERIC(12, 2)) AS montant_rembourse,
        CASE
            WHEN CAST(ANNEE_DEBUT_SOINS AS INTEGER) BETWEEN 1900 AND 2099
             AND CAST(MOIS_DEBUT_SOINS  AS INTEGER) BETWEEN 1    AND 12
             AND CAST(JOUR_DEBUT_SOINS  AS INTEGER) BETWEEN 1    AND 31
            THEN MAKE_DATE(
                    CAST(ANNEE_DEBUT_SOINS AS INTEGER),
                    CAST(MOIS_DEBUT_SOINS  AS INTEGER),
                    CAST(JOUR_DEBUT_SOINS  AS INTEGER)
                 )
            ELSE NULL
        END AS date_debut_soins,
        CASE
            WHEN CAST(ANNEE_PAIEMENT AS INTEGER) BETWEEN 1900 AND 2099
             AND CAST(MOIS_PAIEMENT  AS INTEGER) BETWEEN 1    AND 12
             AND CAST(JOUR_PAIEMENT  AS INTEGER) BETWEEN 1    AND 31
            THEN MAKE_DATE(
                    CAST(ANNEE_PAIEMENT AS INTEGER),
                    CAST(MOIS_PAIEMENT  AS INTEGER),
                    CAST(JOUR_PAIEMENT  AS INTEGER)
                 )
            ELSE NULL
        END AS date_paiement
    FROM source
),

analyse AS (
    SELECT
        ligne_source,
        CASE
            WHEN NUM_SINISTRE              IS NULL THEN 'NUM_SINISTRE manquant'
            WHEN NUM_ADHESION              IS NULL THEN 'NUM_ADHESION manquant'
            WHEN NUM_BENEFICIAIRE          IS NULL THEN 'NUM_BENEFICIAIRE manquant'
            WHEN NUM_BENEFICIAIRE_SINISTRE IS NULL THEN 'NUM_BENEFICIAIRE_SINISTRE manquant'
            WHEN date_debut_soins          IS NULL THEN 'Date début soins invalide ou hors plage'
            WHEN date_paiement             IS NULL THEN 'Date paiement invalide ou hors plage'
            WHEN date_debut_soins > CURRENT_DATE   THEN 'Date début soins dans le futur : ' || date_debut_soins::TEXT
            WHEN date_paiement    > CURRENT_DATE   THEN 'Date paiement dans le futur : '    || date_paiement::TEXT
            WHEN date_paiement < date_debut_soins  THEN 'Date paiement antérieure aux soins'
            WHEN frais_reel_assure < 0             THEN 'FRAIS_REEL_ASSURE négatif : ' || frais_reel_assure::TEXT
            WHEN montant_secu      < 0             THEN 'MONTANT_SECU négatif : '      || montant_secu::TEXT
            WHEN montant_rembourse < 0             THEN 'MONTANT_REMBOURSE négatif : ' || montant_rembourse::TEXT
            ELSE NULL
        END AS raison_rejet
    FROM typed
)

SELECT
    ligne_source :: TEXT AS ligne_source,
    raison_rejet,
    CURRENT_TIMESTAMP       AS date_rejet
FROM analyse
WHERE raison_rejet IS NOT NULL
