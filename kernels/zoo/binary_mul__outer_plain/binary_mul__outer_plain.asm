    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR2 LR2 CR1 ; SET LR6 CR0 ;;
batch:
    SET LR7 CR0 ;;
block:
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR3 CR0 ;;
    INC LR0 1 ;;
channel:
{% if in0_d2 <= 128 and in0_d3 <= 32 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ;;
{% for w in range(in0_d3) %}
    MULT.RC.VE LR6 LR3 0 LR6 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if w < in0_d3 - 1 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6{% endif %} ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
width_loop:
    SET LR4 CR0 ;;
chunk_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ;;
    INC LR4 1 ;;
    BEQ LR4 {{ cr.chunks }} last_chunk ;;
    MULT.RC.VE LR6 LR3 0 LR6 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    B chunk_loop ;;
last_chunk:
    MULT.RC.VE LR6 LR3 0 LR6 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.width }} width_loop ;;
{% endif %}
    INC LR3 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.channels }} batch_end ;;
    BLT.S LR3 {{ cr.lanes }} channel ;;
    B block ;;
batch_end:
    BLT.S LR0 {{ cr.total_blocks }} batch ;;
    HALT ;;
