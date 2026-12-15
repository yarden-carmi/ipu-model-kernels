{# The stored tensor is planes of (d0, d2); each plane holds ceil(d1/64) groups of 64 items, a group being rowsA rows
   of 128 words (64 * d3 words, padded to whole rows). A full group is fA full rows and one partial row (ds partA).
   The last group, when d1 % 64 != 0, holds VB = (d1 % 64) * d3 words: fB full rows, a partial row (ds partB) and zero
   rows (ds zero). Every row is loaded in place, activated and stored; the store's ds names the valid lanes. #}
{% set rowsA = (64 * in0_d3 + 127) // 128 %}
{% set fA = 64 * in0_d3 // 128 %}
{% set partA = 64 * in0_d3 % 128 %}
{% set ga = in0_d1 // 64 %}
{% set VB = (in0_d1 % 64) * in0_d3 %}
{% set fB = VB // 128 %}
{% set partB = VB % 128 %}
{% set zB = rowsA - (VB + 127) // 128 %}
{% set planes = in0_d0 * in0_d2 %}
{% macro row(store_ds, zero=false, extra='') %}
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {{ extra }} ;;
{% endmacro %}
{% macro rows(n, bound, store_ds, zero, tag) %}
{% if n == 1 %}
{{ row(store_ds, zero) }}
{% elif n > 1 %}
    SET LR5 CR0 ;;
loop_{{ tag }}:
{{ row(store_ds, zero, '; INC LR5 1 ; BLT.S LR5 ' ~ bound ~ ' loop_' ~ tag) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if planes > 1 %}
    SET LR3 CR0 ;;
plane:
{% endif %}
{% if ga > 1 %}
    SET LR4 CR0 ;;
grp:
{% endif %}
{% if ga >= 1 %}
{{ rows(fA, cr.fa_b, cr.full, false, 'fa') }}
{% if partA %}
{{ row(cr.partA) }}
{% endif %}
{% endif %}
{% if ga > 1 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.ga_b }} grp ;;
{% endif %}
{% if VB > 0 %}
{{ rows(fB, cr.fb_b, cr.full, false, 'fb') }}
{% if partB %}
{{ row(cr.partB) }}
{% endif %}
{{ rows(zB, cr.zb_b, cr.zero, true, 'zb') }}
{% endif %}
{% if planes > 1 %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_b }} plane ;;
{% endif %}
    HALT ;;
