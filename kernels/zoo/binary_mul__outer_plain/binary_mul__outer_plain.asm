{% if broadcast == 'col' and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; DEC LR2 1 ; DEC LR3 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% if in0_d0 * in0_d2 * in0_d3 > 1 %}
pixel_stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.pipeline_limit }} pixel_stream ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
{% elif broadcast == 'none' and in0_d1 == 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; DEC LR3 1 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR3 1 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.pixel_limit }} stream ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; DEC LR3 1 ;;
pixel:
    SET LR4 CR0 ;;
channel:
{% if broadcast == 'none' %}
    SET LR1 LR2 ;;
{% elif broadcast == 'col' %}
    SET LR1 LR4 ;;
{% elif broadcast == 'row' %}
    SET LR1 LR5 ;;
{% else %}
    SET LR1 CR0 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.{% if broadcast == 'row' or broadcast == 'scalar' %}VE LR0 LR0{% else %}VV LR0 R0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR3 1 ;;
{% if in0_d1 % 128 != 0 and in0_d1 > 128 %}
    BEQ LR4 {{ cr.channel_limit }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; B channel ;;
last_chunk:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
{% if broadcast == 'row' %}
    INC LR5 1 ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.pixel_limit }} pixel ;;
    HALT ;;
{% endif %}
