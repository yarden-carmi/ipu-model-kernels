{% macro add_row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; SET LR7 LR2 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BGT.S LR6 CR0 row ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.channels }} ;;
channel:
    SET LR4 {{ cr.groups }} ;;
group:
    SET LR5 LR2 ; SET LR6 {{ cr.group_rows }} ; DEC LR4 1 ; BGT.S LR4 CR1 row ;;
    SET LR6 {{ cr.last_rows }} ;;
row:
    {{ add_row() }}
    ADD LR5 LR5 {{ cr.group_stride }} ; BEQ LR2 LR5 next ;;
    SUB LR8 LR5 CR1 ;;
pad:
    SET LR7 LR2 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BLT.S LR2 LR8 pad ;;
next:
    BGT.S LR4 CR0 group ;;
    DEC LR3 1 ; BGT.S LR3 CR1 channel ;;
    HALT ;;
