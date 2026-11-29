{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    // Compare a local zero against the host-computed tail flag.
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 {{ cr.has_tail }} fast ;;
loop:
    BEQ LR3 {{ cr.plane_last }} last ;;
    {{ row(cr.full ~ '.L') }}
    INC LR3 1 ; BEQ LR0 CR0 loop ;;
last:
    {{ row(cr.tail ~ '.L') }}
    SET LR3 CR0 ; BLT.S LR4 {{ cr.rows }} loop ;;
    HALT ;;
fast:
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; BEQ LR1 {{ cr.rows }} final ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; BEQ LR0 CR0 fast ;;
final:
    MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; HALT ;;
