{# Each head occupies 64 alternating source lanes. Scatter the products to
   odd output lanes, then add in2 and fill the even lanes from in3. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for head in range(out0_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR1 {{ head // 2 }} ; ADDBI LRD2 {{ 1 + (head % 2) * 64 }} ; ADDBI LRD4 1 ;;
    DEC LR6 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; INC LR6 1 ;;
mul_{{ head }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD2 2 ; ADDBI LRD4 2 ; INC LR6 1 ; BLT.S LR6 {{ cr.limit }} mul_{{ head }} ;;
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    INC LR1 {{ head }} ; DEC LR8 1 ; DEC LR6 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
add_{{ head }}:
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; INC LR6 1 ; INC LR8 2 ; BLT.S LR6 {{ cr.limit }} add_{{ head }} ;;
    SET LR6 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR1 {{ cr.in3 }} ;;
    DEC LR6 1 ; DEC LR8 2 ;;
stack_{{ head }}:
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR6 1 ; INC LR8 2 ; BLT.S LR6 {{ cr.limit }} stack_{{ head }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% endfor %}
    HALT ;;
