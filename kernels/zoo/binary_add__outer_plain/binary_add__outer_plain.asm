{# Traverse output rows in spatial order, gathering the first input's
   transposed spatial row order directly. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR8 CR0 ;;
height:
    SET LR7 CR0 ; SET LR10 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d3 > 1 %}
width:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR4 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR10 LR10 {{ cr.step }} ; INC LR6 1 ; INC LR7 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ; BLT.S LR7 {{ cr.width }} width ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR4 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR6 1 ;;
    INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.height }} height ;;
    ADD LR5 LR5 {{ cr.batch_step }} ; INC LR9 1 ; BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
