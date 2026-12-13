    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    {% if out0_d3 == 32 %}INC LR1 1 ; {% endif %}DEC LR2 1 ; SET LR5 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    SET LR0 CR0 ;;
row:
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; INC LR1 {% if out0_d3 == 32 %}2{% else %}1{% endif %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
block:
    MULT.RC.VE LR0 LR4 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; INC LR1 {% if out0_d3 == 32 %}2{% else %}1{% endif %} ; INC LR4 1 ; ADDBI LRD14 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.width }} block ;;
    MULT.RC.VE LR0 LR4 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; INC LR1 {% if out0_d3 == 32 %}2{% else %}1{% endif %} ; INC LR4 1 ; ADDBI LRD14 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.heads }} row ;;
    HALT ;;
