    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR3 1 ; DEC LR6 1 ;;
channel:
{% if broadcast == 'col' %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
{% endif %}
    SET LR4 CR0 ;;
column:
{% if in0_d2 > 128 %}
{% if in0_d2 > 256 %}
    SET LR5 CR0 ;;
chunk:
{% endif %}
{% if broadcast != 'col' %}
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if broadcast == 'col' %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR1 1 {% if in0_d2 > 256 %}; INC LR5 1 ; BLT.S LR5 {{ cr.chunks }} chunk{% endif %} ;;
{% endif %}
{% if broadcast != 'col' %}
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if broadcast == 'col' %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.width }} column ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
