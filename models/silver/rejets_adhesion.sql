{{ config(materialized = 'table', schema = 'silver') }}

with source as (
    select
        row_number() over () as ligne_source,
        "NUM_ADHESION_NORMALISE",
        "NUM_BENEFICIAIRE_UNIQUE",
        "NUM_BENEFICIAIRE",
        "DATE_NAISSANCE_ASSURE",
        "DATE_NAISSANCE_BENEFICIAIRE",
        "CODE_POSTAL",
        "EXERCICE_PAIEMENT"
    from {{ source('bronze', 'bronze_adhesion_detail') }}
),

detection as (
    select
        ligne_source,
        "NUM_ADHESION_NORMALISE",
        "NUM_BENEFICIAIRE_UNIQUE",
        "NUM_BENEFICIAIRE",
        "DATE_NAISSANCE_ASSURE",
        "DATE_NAISSANCE_BENEFICIAIRE",
        "CODE_POSTAL",
        "EXERCICE_PAIEMENT",
        case
            when nullif(trim("NUM_ADHESION_NORMALISE"), '') is null
                then 'NUM_ADHESION_NORMALISE manquant'
            when trim("NUM_ADHESION_NORMALISE") !~ '^\d+$'
                then 'NUM_ADHESION_NORMALISE non numerique'
            when nullif(trim("NUM_BENEFICIAIRE_UNIQUE"), '') is null
                then 'NUM_BENEFICIAIRE_UNIQUE manquant'
            when nullif(trim("NUM_BENEFICIAIRE"), '') is null
                then 'NUM_BENEFICIAIRE manquant'
            when trim("NUM_BENEFICIAIRE") !~ '^\d+$'
                then 'NUM_BENEFICIAIRE non numerique'
            when nullif(trim("CODE_POSTAL"), '') is null
                then 'CODE_POSTAL manquant'
            when trim("CODE_POSTAL") !~ '^\d{1,5}$'
                then 'CODE_POSTAL invalide'
            when nullif(trim("EXERCICE_PAIEMENT"), '') is null
                then 'EXERCICE_PAIEMENT manquant'
            when trim("EXERCICE_PAIEMENT") !~ '^\d{4}$'
                then 'EXERCICE_PAIEMENT invalide'
            when trim("DATE_NAISSANCE_ASSURE") !~ '^\d{2}/\d{2}/\d{4}$'
                then 'DATE_NAISSANCE_ASSURE invalide'
            when trim("DATE_NAISSANCE_BENEFICIAIRE") !~ '^\d{2}/\d{2}/\d{4}$'
                then 'DATE_NAISSANCE_BENEFICIAIRE invalide'
        end as raison_rejet
    from source
)

select
    ligne_source,
    "NUM_ADHESION_NORMALISE" as num_adhesion_source,
    "NUM_BENEFICIAIRE_UNIQUE" as num_beneficiaire_unique_source,
    "NUM_BENEFICIAIRE" as num_beneficiaire_source,
    raison_rejet,
    current_timestamp as date_rejet
from detection
where raison_rejet is not null
