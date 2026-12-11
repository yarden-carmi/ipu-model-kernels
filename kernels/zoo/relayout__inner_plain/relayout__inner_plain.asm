{# Stream rows in the common last-dimension lane layout. #}
{% macro copy(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
row:
{% set full = (in0_d2 - 1) // 128 %}
{% if full > 32 %}
    SET LR3 CR0 ;;
chunks:
    {{ copy(cr.active, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_limit ~ ' chunks') }}
{% else %}
{% for i in range(full) %}
    {{ copy(cr.active) }}
{% endfor %}
{% endif %}
    {{ copy(cr.tail_mask, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.row_limit ~ ' row') }}
    HALT ;;
