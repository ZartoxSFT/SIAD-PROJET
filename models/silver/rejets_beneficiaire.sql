{{ config(materialized = 'table', schema = 'silver') }}

with source as (
    select
        row_number() over () as ligne_source,
        "NUM_BENEFICIAIRE",
        "SEXE",
        "REGIME_SOCIAL"
    from {{ source('bronze', 'bronze_beneficiaire') }}
),

detection as (
    select
        ligne_source,
        "NUM_BENEFICIAIRE",
        "SEXE",
        "REGIME_SOCIAL",
        case
            when nullif(trim("NUM_BENEFICIAIRE"), '') is null
                then 'NUM_BENEFICIAIRE manquant'
            when trim("NUM_BENEFICIAIRE") !~ '^\d+$'
                then 'NUM_BENEFICIAIRE non numerique : ' || trim("NUM_BENEFICIAIRE")
            when "SEXE" is null
                then 'SEXE manquant'
            when upper(trim("SEXE")) not in ('M', 'F')
                then 'SEXE invalide : ' || coalesce(quote_literal(trim("SEXE")), 'NULL')
        end as raison_rejet
    from source
)

select
    ligne_source,
    "NUM_BENEFICIAIRE" as num_beneficiaire_source,
    "SEXE" as sexe_source,
    "REGIME_SOCIAL" as regime_social_source,
    raison_rejet,
    current_timestamp as date_rejet
from detection
where raison_rejet is not null
