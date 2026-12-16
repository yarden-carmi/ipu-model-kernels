{# Stored tensor: each plane (d0, d1, d2) holds ceil(d3/128) rows of 128 lanes, d3 along the lanes, zero padded.
   Each row is loaded in place, activated and stored; full rows store all 128 lanes, the last row of a plane stores
   its d3 % 128 valid lanes (ds partA), so its padding lanes are written as zero. #}
{% set planes = in0_d0 * in0_d1 * in0_d2 %}
{% set fA = in0_d3 // 128 %}
{% set partA = in0_d3 % 128 %}
{% macro row(store_ds, extra='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {{ extra }} ;;
{% endmacro %}
{% macro rows(n, bound, store_ds, tag) %}
{% if n == 1 %}
{{ row(store_ds) }}
{% elif n > 1 %}
    SET LR5 CR0 ;;
loop_{{ tag }}:
{{ row(store_ds, '; INC LR5 1 ; BLT.S LR5 ' ~ bound ~ ' loop_' ~ tag) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if planes > 1 %}
plane:
{% endif %}
{{ rows(fA, cr.fa_b, cr.full, 'fa') }}
{% if partA and planes > 1 %}
{{ row(cr.partA, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.planes_b ~ ' plane') }}
{% elif partA %}
{{ row(cr.partA) }}
{% elif planes > 1 %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_b }} plane ;;
{% endif %}
    HALT ;;
