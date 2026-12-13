    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    DEC LR2 1 ;;
channel:
    SET LR3 CR0 ; SET LR12 LR9 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    ADDB LRD4 LR8 ;;
{% if broadcast == 'col' %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
{% endif %}
width:
    SET LR1 LR12 ; SET LR10 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
{% if broadcast == 'row' %}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d2 > 1 %}
{% if broadcast == 'row' %}
    MULT.RC.VE LR0 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR1 LR1 {{ cr.step_y }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR10 1 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR1 LR1 {{ cr.step_y }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR10 1 ;;
{% endif %}
height:
{% if broadcast == 'row' %}
    MULT.RC.VE LR0 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR1 LR1 {{ cr.step_y }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR10 1 ; BLT.S LR10 {{ cr.height_limit }} height ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; ADD LR1 LR1 {{ cr.step_y }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR10 1 ; BLT.S LR10 {{ cr.height_limit }} height ;;
{% endif %}
{% else %}
{% if broadcast == 'row' %}
    MULT.RC.VE LR0 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR12 LR12 {{ cr.step_x }} ; INC LR3 1 ; BLT.S LR3 {{ cr.width_limit }} width ;;
    INC LR8 1 ; INC LR11 1 ;;
    BLT.S LR8 {{ cr.last_lane }} no_wrap ;;
    SET LR8 CR0 ; INC LR9 1 ;;
no_wrap:
    BLT.S LR11 {{ cr.channel_limit }} channel ;;
    HALT ;;
