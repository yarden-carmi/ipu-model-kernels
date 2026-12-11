{# Gather input scalars in place, processing a row of output channels. #}
{% macro digit(prefetch=true) -%}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endif %}
{%- endmacro %}
{% macro chunk(label, count, stop, repeat=false) %}
{{ label }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
{% if count > 1 %}
{{ label }}_lane:
    {{ digit() }} ;;
    {{ digit() }} ;;
    {{ digit() }} ; INC LR6 1 ; BLT.S LR6 {{ stop }} {{ label }}_lane ;;
{% endif %}
    {{ digit() }} ;;
    {{ digit() }} ;;
    {{ digit(false) }}{% if repeat %} ; INC LR5 1 ; BLT.S LR5 {{ cr.last_full_chunk }} {{ label }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
row:
    SET LR11 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
block:
    SET LR2 LR8 ; SET LR5 CR0 ;;
    DEC LR2 1 ;;
{% if bias %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    INC LR4 3 ; MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% if k >= 128 %}
    {{ chunk('full_chunk', 128, cr.full_count, k >= 256) }}
{% endif %}
{% if k % 128 %}
    {{ chunk('tail_chunk', k % 128, cr.tail_count) }}
{% endif %}
    INC LR11 1 ; BLT.S LR11 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} row ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B block ;;
