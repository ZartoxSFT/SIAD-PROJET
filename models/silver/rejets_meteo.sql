{{ config(materialized = 'table', schema = 'silver') }}

{% set number_pattern = '^-?\\d+(\\.\\d+)?([eE][+-]?\\d+)?$' %}

with source as (
    select
        row_number() over () as ligne_source,
        date,
        departement,
        tempmin,
        tempmax,
        ventmax,
        precip
    from {{ source('bronze', 'bronze_meteo_by_dep') }}
),

typed as (
    select
        *,
        case when trim(date) ~ '^\d{4}-\d{2}-\d{2}$' then to_date(trim(date), 'YYYY-MM-DD') end as date_meteo,
        lpad(trim(departement), 2, '0') as code_departement,
        case when trim(tempmin) ~ '{{ number_pattern }}' then trim(tempmin)::numeric(8,2) end as temp_min,
        case when trim(tempmax) ~ '{{ number_pattern }}' then trim(tempmax)::numeric(8,2) end as temp_max
    from source
),

detection as (
    select
        *,
        case
            when date_meteo is null then 'date_meteo invalide'
            when code_departement is null or length(code_departement) <> 2 then 'code_departement invalide'
            when temp_min is null then 'temp_min invalide'
            when temp_max is null then 'temp_max invalide'
            when temp_min > temp_max then 'temp_min superieure a temp_max'
        end as raison_rejet
    from typed
)

select
    ligne_source,
    date as date_source,
    departement as departement_source,
    tempmin as tempmin_source,
    tempmax as tempmax_source,
    ventmax as ventmax_source,
    precip as precip_source,
    raison_rejet,
    current_timestamp as date_rejet
from detection
where raison_rejet is not null
