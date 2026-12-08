{% macro add_row(mask, counter, target, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; DEC {{ counter }} 1 ; BNE {{ counter }} CR0 {{ target }} {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR3 {{ cr.pixels }} ;;
pixel:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d1 > 128 %}
    SET LR2 {{ cr.chunks }} ;;
chunk:
    {{ add_row(cr.full, 'LR2', 'chunk', true) }}
{% endif %}
    {{ add_row(cr.last, 'LR3', 'pixel', false) }}
    HALT ;;
