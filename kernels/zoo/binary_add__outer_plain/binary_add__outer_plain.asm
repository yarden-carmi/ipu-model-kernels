{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
plane:
    SET LR2 CR0 ;;
{% if out0_d1 > 128 %}
chunk:
    {{ add_row('CR15') }}
    INC LR2 1 ;;
    {# The final chunk uses the tail mask. #}
    SET LR3 LR2 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} chunk ;;
{% endif %}
    {{ add_row(cr.tail) }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.planes }} plane ;;
    HALT ;;
