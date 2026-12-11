{% set chunks = (in0_d3 + 127) // 128 %}
{% if broadcast == 'row' and in1_d1 == 1 and chunks == 1 and in0_d1 <= 32 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; DEC LR3 1 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
pixel_fast:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% for c in range(in0_d1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 {% if loop.last %}; INC LR5 1 ; BLT.S LR5 {{ cr.pixel_limit }} pixel_fast{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR2 1 ; DEC LR3 1 ;;
pixel:
    SET LR4 CR0 ;;
channel:
{% if broadcast == 'col' %}
    SET LR1 LR4 ;;
{% elif broadcast == 'scalar' %}
    SET LR1 CR0 ;;
{% else %}
    SET LR1 LR5 ;;
{% endif %}
{% for i in range(chunks) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.{% if broadcast == 'row' %}VV LR0 R0{% else %}VE LR0 LR0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if broadcast == 'row' %}; INC LR1 1{% endif %} ;;
{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
{% if broadcast == 'row' %}
    INC LR5 {{ chunks }} ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.pixel_limit }} pixel ;;
    HALT ;;
{% endif %}
