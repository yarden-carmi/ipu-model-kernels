{% if out0_d2 % (128 // out0_d3) == 0 or out0_d2 <= (128 // out0_d3) %}
{% macro first() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3)) > 1 %}
fast_row:
    {{ first() }}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} fast_row ;;
{% endif %}
    {{ first() }}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    INC LR1 1 ;;
    BEQ LR1 {{ cr.plane_rows }} last ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;; 
    BLT.S LR0 {{ cr.rows }} row ;;
    HALT ;;
last:
    MULT.VE LR2 CR1 0 LR2 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR1 CR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
