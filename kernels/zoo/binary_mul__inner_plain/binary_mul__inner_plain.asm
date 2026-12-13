{# Traverse rows in the producer's N,Y,C order. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 LR5 ;;
pixel:
    SET LR8 CR0 ; SET LR9 LR7 ;;
channel:
    SET LR10 CR0 ; SET LR11 LR9 ;;
chunk:
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.{% if broadcast == 'col' or broadcast == 'scalar' %}VE{% else %}VV{% endif %} LR0 {% if broadcast == 'col' or broadcast == 'scalar' %}LR0{% else %}R0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR10 1 {% if in1_d3 > 1 %}; INC LR11 1{% endif %} ;;
    BLT.S LR10 {{ cr.chunks }} chunk ;;
    INC LR8 1 ;;
{% if in1_d1 > 1 %}
    ADD LR9 LR9 {{ cr.in1_chunks }} ;;
{% endif %}
    BLT.S LR8 {{ cr.channels }} channel ;;
    INC LR6 1 ;;
{% if in1_d2 > 1 %}
    ADD LR7 LR7 {{ cr.in1_y_step }} ;;
{% endif %}
    BLT.S LR6 {{ cr.height }} pixel ;;
    INC LR4 1 ;;
{% if in1_d0 > 1 %}
    ADD LR5 LR5 {{ cr.in1_n_step }} ;;
{% endif %}
    BLT.S LR4 {{ cr.batches }} batch ;;
    HALT ;;
