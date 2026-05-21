{{ config(materialized = 'table', schema = 'silver') }}

with source as (
    select
        row_number() over () as ligne_source,
        "Niveau" as niveau,
        "Code" as code,
        "Catégorie" as categorie,
        "Famille_métier" as famille_metier,
        "Intitulé" as intitule
    from {{ source('bronze', 'bronze_classification_ccn_idcc218') }}
),

detection as (
    select
        *,
        case
            when nullif(trim(code), '') is null then 'code profession manquant'
        end as raison_rejet
    from source
)

select
    ligne_source,
    niveau as niveau_source,
    code as code_source,
    categorie as categorie_source,
    famille_metier as famille_metier_source,
    intitule as intitule_source,
    raison_rejet,
    current_timestamp as date_rejet
from detection
where raison_rejet is not null
