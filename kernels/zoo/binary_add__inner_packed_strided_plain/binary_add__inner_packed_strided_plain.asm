{% if out0_d0 * out0_d1 == 64 and out0_d2 % 2 == 0 %}
    INC LR4 64 ; SET LR3 {{ cr.minus_one }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
half_row:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 ; INC LR2 1 ;;
    BEQ LR1 {{ cr.rows }} half_done ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; B half_row ;;
half_done:
    HALT ;;
{% elif (out0_d0 * out0_d1) % 128 == 0 and out0_d2 * (out0_d0 * out0_d1 // 128) > 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR13 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} fast_row ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; HALT ;;
{% else %}
{% macro add_row(mask) %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR3 {{ cr.width }} ; INC LR6 128 ;;
row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR7 LR2 CR1 ; BEQ LR3 CR1 tail ;;
    BEQ LR4 CR0 full ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR6 ;;
full:
    {{ add_row('CR15.L') }}
    INC LR1 1 ; INC LR2 1 ; DEC LR3 1 ; B row ;;
tail:
    ADD LR5 LR4 {{ cr.valid }} ;;
    BGE.S LR6 LR5 tail_ready ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR6 ;;
tail_ready:
    {{ add_row(cr.tail ~ '.L') }}
    INC LR1 1 ; SET LR3 {{ cr.width }} ; SET LR4 LR5 ;;
    BEQ LR1 {{ cr.rows }} finish ;;
    BLT.S LR4 LR6 row ;;
    DEC LR4 128 ; INC LR2 1 ; B row ;;
finish:
    HALT ;;
{% endif %}
