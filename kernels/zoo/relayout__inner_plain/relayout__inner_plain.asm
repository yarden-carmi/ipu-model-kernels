{# Walk output N,C,H order, gathering the corresponding input rows. #}
{% macro transfer(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; SET LR4 CR0 ;;
batch:
    SET LR5 LR3 ; SET LR6 CR0 ;;
channel:
    SET LR7 LR5 ; SET LR8 CR0 ;;
{% if in0_d3 <= 128 %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% if in0_d2 > 1 %}
height:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 {{ cr.groupstride }} ; INC LR2 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR8 {{ cr.heightlimit }} height ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% else %}
height:
    SET LR1 LR7 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
chunks:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR9 {{ cr.chunklimit }} chunks ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ADD LR7 LR7 {{ cr.groupstride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.one }} height ;;
{% endif %}
    INC LR6 1 ; ADD LR5 LR5 {{ cr.chunkstride }} ; BLT.S LR6 {{ cr.channels }} channel ;;
    ADD LR3 LR3 {{ cr.batchstride }} ; INC LR4 1 ; BLT.S LR4 {{ cr.groups }} batch ;;
    HALT ;;
