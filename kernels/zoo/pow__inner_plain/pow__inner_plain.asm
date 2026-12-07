{% macro square(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.width }} ;;
loop:
{% if out0_d1 % 128 == 0 %}
    {{ square(cr.full ~ '.L') }}
{% else %}
    DEC LR2 1 ; BEQ LR2 CR0 last ;;
    {{ square(cr.full ~ '.L') }}
    B next ;;
last:
    {{ square(cr.tail ~ '.L') }}
    SET LR2 {{ cr.width }} ;;
next:
{% endif %}
    BEQ LR1 {{ cr.limit }} end ; INC LR1 1 ;;
    B loop ;;
end:
    HALT ;;
