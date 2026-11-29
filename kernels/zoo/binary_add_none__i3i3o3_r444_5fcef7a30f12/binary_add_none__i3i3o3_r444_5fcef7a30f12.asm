{% macro add_row(mask, branch='') %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ branch }} ;;
{% endmacro %}
    INC LR2 128 ; BEQ {{ cr.full }} {{ cr.tail }} fast ;;
channel:
    SET LR3 CR0 ; BEQ {{ cr.last }} CR0 final ;;
row:
    {{ add_row(cr.full) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.row_end }} row ;;
final:
    {{ add_row(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
    HALT ;;
fast:
    {{ add_row(cr.full, '; BLT.S LR4 ' ~ cr.rows ~ ' fast') }}
    HALT ;;
