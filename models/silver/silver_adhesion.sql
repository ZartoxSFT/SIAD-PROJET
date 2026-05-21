{{ config(materialized = 'table', schema = 'silver') }}

with source as (
    select
        "NUM_ADHESION_NORMALISE",
        "NUM_BENEFICIAIRE_UNIQUE",
        "NUM_BENEFICIAIRE",
        "DATE_NAISSANCE_ASSURE",
        "DATE_NAISSANCE_BENEFICIAIRE",
        "CODE_POSTAL",
        "EXERCICE_PAIEMENT",
        "FORMULE",
        "TYPE_BENEFICIAIRE",
        "CODE_PROFESSION",
        "CODE_PRODUIT",
        "CODE_GARANTIE"
    from {{ source('bronze', 'bronze_adhesion_detail') }}
),

cleaned as (
    select
        case
            when trim("NUM_ADHESION_NORMALISE") ~ '^\d+$'
            then trim("NUM_ADHESION_NORMALISE")::integer
        end as num_adhesion,
        nullif(trim("NUM_BENEFICIAIRE_UNIQUE"), '') as num_beneficiaire_unique,
        case
            when trim("NUM_BENEFICIAIRE") ~ '^\d+$'
            then trim("NUM_BENEFICIAIRE")::integer
        end as num_beneficiaire,
        case
            when trim("CODE_POSTAL") ~ '^\d{1,5}$'
            then lpad(trim("CODE_POSTAL"), 5, '0')
        end as code_postal,
        case
            when trim("EXERCICE_PAIEMENT") ~ '^\d{4}$'
            then trim("EXERCICE_PAIEMENT")::integer
        end as exercice_paiement,
        case
            when trim("DATE_NAISSANCE_ASSURE") ~ '^\d{2}/\d{2}/\d{4}$'
            then to_date(trim("DATE_NAISSANCE_ASSURE"), 'DD/MM/YYYY')
        end as date_naissance_assure,
        case
            when trim("DATE_NAISSANCE_BENEFICIAIRE") ~ '^\d{2}/\d{2}/\d{4}$'
            then to_date(trim("DATE_NAISSANCE_BENEFICIAIRE"), 'DD/MM/YYYY')
        end as date_naissance_beneficiaire,
        nullif(trim("FORMULE"), '') as formule,
        upper(nullif(trim("TYPE_BENEFICIAIRE"), '')) as type_beneficiaire,
        upper(nullif(trim("CODE_PROFESSION"), '')) as code_profession,
        nullif(trim("CODE_PRODUIT"), '') as code_produit,
        nullif(trim("CODE_GARANTIE"), '') as code_garantie
    from source
)

select *
from cleaned
