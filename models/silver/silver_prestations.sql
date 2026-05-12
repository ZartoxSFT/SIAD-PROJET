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
        DESIGNATION_ACTE,
        LIBELLE_BAREME,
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
        CAST(NUM_SINISTRE              AS BIGINT)       AS num_sinistre,
        CAST(NUM_ADHESION              AS INTEGER)      AS num_adhesion,
        TRIM(ACTE)                                      AS acte,
        TRIM(DESIGNATION_ACTE)                         AS designation_acte,
        TRIM(LIBELLE_BAREME)                           AS libelle_bareme,
        CAST(NUM_BENEFICIAIRE          AS INTEGER)      AS num_beneficiaire,
        CAST(NUM_BENEFICIAIRE_SINISTRE AS INTEGER)      AS num_beneficiaire_sinistre,

        -- Reconstruction de la date de début de soins (avec garde-fou sur les plages)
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

        -- Reconstruction de la date de paiement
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
        END AS date_paiement,

        CAST(FRAIS_REEL_ASSURE AS NUMERIC(12, 2)) AS frais_reel_assure,
        CAST(MONTANT_SECU      AS NUMERIC(12, 2)) AS montant_secu,
        CAST(MONTANT_REMBOURSE AS NUMERIC(12, 2)) AS montant_rembourse
    FROM source
),

valides AS (
    SELECT *
    FROM typed
    WHERE num_sinistre              IS NOT NULL
      AND num_adhesion              IS NOT NULL
      AND num_beneficiaire          IS NOT NULL
      AND num_beneficiaire_sinistre IS NOT NULL
      AND date_debut_soins          IS NOT NULL
      AND date_paiement             IS NOT NULL
      AND date_debut_soins          <= CURRENT_DATE   -- pas de date future
      AND date_paiement             <= CURRENT_DATE
      AND date_paiement             >= date_debut_soins  -- le paiement ne précède pas les soins
      AND frais_reel_assure         >= 0
      AND montant_secu              >= 0
      AND montant_rembourse         >= 0
),

-- Suppression des doublons exacts
deduped AS (
    SELECT DISTINCT
        num_sinistre,
        num_adhesion,
        acte,
        designation_acte,
        libelle_bareme,
        num_beneficiaire,
        num_beneficiaire_sinistre,
        date_debut_soins,
        date_paiement,
        frais_reel_assure,
        montant_secu,
        montant_rembourse
    FROM valides
)

SELECT * FROM deduped
