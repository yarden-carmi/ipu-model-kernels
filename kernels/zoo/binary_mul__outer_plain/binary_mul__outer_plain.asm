    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
channel:
    SET LR5 CR0 ;;
column:
{% if (in0_d2 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
{% for i in range((in0_d2 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if broadcast == 'none' %}
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.lane_tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR2 1 {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3{% endif %} ;;
{% else %}
    MULT.RC.VE LR3 LR3 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.lane_tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3{% endif %} ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if broadcast == 'none' %}
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.lane_tail if in0_d2 <= 128 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR2 1 ;;
{% else %}
    MULT.RC.VE LR3 LR3 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.lane_tail if in0_d2 <= 128 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.chunks }} chunk ;;
{% endif %}
{% if broadcast == 'row' %}
    INC LR1 1 ;;
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.width }} column ;;
{% if broadcast == 'col' %}
    INC LR1 1 ;;
{% elif broadcast == 'row' %}
    SET LR1 CR0 ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
