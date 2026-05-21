{{ config(materialized = 'table', schema = 'silver') }}

with cleaned as (
    select
        case
            when nullif(trim(code), '') is not null
            then upper(trim(code))
        end as code_profession,
        case
            when nullif(trim(niveau), '') is not null and trim(niveau) ~ '^\d+$'
            then trim(niveau)::integer
        end as niveau,
        initcap(nullif(trim(categorie), '')) as categorie,
        initcap(nullif(trim(famille_metier), '')) as famille_metier,
        nullif(trim(intitule), '') as intitule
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
