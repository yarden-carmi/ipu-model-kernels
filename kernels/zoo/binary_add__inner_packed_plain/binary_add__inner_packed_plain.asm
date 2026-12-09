    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
plane:
    SET LR1 {{ cr.source_init }} ; SET LR8 CR0 ;;
column:
    SET LR3 {{ cr.dest_init }} ; SET LR9 LR6 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for i in range(in0_d2 // 2) %}
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 6{% if not loop.first %} ; ADDBI LRD2 2{% endif %}{% if not loop.last %} ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1{% else %} ; LD.MULT R1 LR8 {{ cr.operand }}{% endif %} ;;
{% endfor %}
    MULT.VE LR10 CR1 0 LR4 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ADDBI LRD0 1 ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; SET LR11 LR5 ; INC LR5 1 ; BLT.S LR8 {{ cr.period }} column ;;
    ADD LR6 LR6 {{ cr.input_step }} ; BLT.S LR5 {{ cr.rows_last }} plane ;;
    HALT ;;
