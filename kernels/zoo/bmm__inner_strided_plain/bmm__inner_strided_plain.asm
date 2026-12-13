{# Keep the left chunk resident while streaming a tile of right columns. #}
{% macro dot(ds, first) -%}
    MULT.RC.VV LR9 R0 0 LR9 {{ ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR5 {{ ds }}.L
{%- endmacro %}

{% macro columns(tag, ds, first) %}
{{ tag }}:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ; SET LR5 CR0 ; ADD LR7 LR4 LR14 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; DEC LR5 1 ; BEQ LR1 CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    {{ dot(ds, first) }} ; INC LR5 1 ; ADD LR7 LR7 {{ cr.achunks }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR5 LR12 {{ tag }}_loop ;;
{{ tag }}_last:
    {{ dot(ds, first) }} ; INC LR5 1 ; INC LR6 1 ; INC LR14 1 ;;
{% endmacro %}

    SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR11 {{ cr.groups }} ;;
batch:
    SET LR10 LR13 ; ADD LR4 LR3 {{ cr.plane }} ;;
row:
    SET LR1 {{ cr.n }} ;;
tile:
    SET LR12 LR1 ; SET LR6 LR3 ; SET LR14 CR0 ; BLT.S LR1 {{ cr.lanes }} width_ready ;;
    SET LR12 {{ cr.lanes }} ;;
width_ready:
    DEC LR12 3 ;;
{% if k > 128 %}
    SET LR8 LR15 ;;
    {{ columns('first_full', cr.full, true) }}
chunks:
    DEC LR8 1 ;;
    BEQ LR8 CR1 last_chunk ;;
    {{ columns('more_full', cr.full, false) }}
    B chunks ;;
    {{ columns('last_chunk', cr.ktail, false) }}
{% else %}
    {{ columns('first_tail', cr.ktail, true) }}
{% endif %}
    BLT.S {{ cr.lanes }} LR1 store_full ;;
    B store_tail ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR4 LR4 {{ cr.rtile }} ; DEC LR1 128 ;;
    INC LR2 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR3 {{ cr.achunks }} ; DEC LR10 1 ;;
    INC LR2 1 ; SUB LR4 LR4 {{ cr.rrewind }} ; BNE LR10 CR0 row ;;
    ADD LR3 LR4 {{ cr.plane }} ; DEC LR11 1 ;;
    BNE LR11 CR0 batch ;;
    HALT ;;
