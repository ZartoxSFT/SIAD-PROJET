{{ config(materialized = 'table', schema = 'silver') }}

{% set number_pattern = '^-?\\d+(\\.\\d+)?([eE][+-]?\\d+)?$' %}

with source as (
    select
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
        case
            when trim(date) ~ '^\d{4}-\d{2}-\d{2}$'
            then to_date(trim(date), 'YYYY-MM-DD')
        end as date_meteo,
        lpad(trim(departement), 2, '0') as code_departement,
        case when trim(tempmin) ~ '{{ number_pattern }}' then trim(tempmin)::numeric(8,2) end as temp_min,
        case when trim(tempmax) ~ '{{ number_pattern }}' then trim(tempmax)::numeric(8,2) end as temp_max,
        case when ventmax is not null and trim(ventmax) ~ '{{ number_pattern }}' then trim(ventmax)::numeric(8,2) end as vent_max,
        case when precip is not null and trim(precip) ~ '{{ number_pattern }}' then trim(precip)::numeric(8,4) end as precipitation
    from source
),

valides as (
    select *
    from typed
    where date_meteo is not null
      and code_departement is not null
      and length(code_departement) = 2
      and temp_min is not null
      and temp_max is not null
      and temp_min <= temp_max
),

deduped as (
    select distinct on (date_meteo, code_departement)
        date_meteo,
        to_char(date_meteo, 'DD-MM-YYYY') as date_meteo_dd_mm_yyyy,
        code_departement,
        temp_min,
        temp_max,
        round((temp_min + temp_max) / 2, 2) as temperature,
        vent_max,
        precipitation
    from valides
    order by date_meteo, code_departement
)

select *
from deduped
