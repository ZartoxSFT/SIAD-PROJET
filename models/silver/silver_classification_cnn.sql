{{ config(materialized = 'table', schema = 'silver') }}

with cleaned as (
    select
        case
            when nullif(trim("Code"), '') is not null
            then upper(trim("Code"))
        end as code_profession,
        case
            when nullif(trim("Niveau"), '') is not null and trim("Niveau") ~ '^\d+$'
            then trim("Niveau")::integer
        end as niveau,
        nullif(trim("Catégorie"), '') as categorie,
        nullif(trim("Famille_métier"), '') as famille_metier,
        nullif(trim("Intitulé"), '') as intitule
    from {{ source('bronze', 'bronze_classification_ccn_idcc218') }}
),

ranked as (
    select
        *,
        row_number() over (
            partition by code_profession
            order by niveau nulls last, categorie, famille_metier, intitule
        ) as rang
    from cleaned
    where code_profession is not null
)

select
    code_profession,
    niveau,
    categorie,
    famille_metier,
    intitule
from ranked
where rang = 1
