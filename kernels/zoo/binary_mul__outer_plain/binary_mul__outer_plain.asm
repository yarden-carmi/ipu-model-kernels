{% set cb = (in0_d1 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR10 1 ;;
    INC LR2 128 ;;
    {% if in0_d3 <= 128 %}DEC LR12 1 ;;{% endif %}
row:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
    LD.MULT.CYCLIC LR4 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR2 ;;
    ADD LR7 LR3 LR6 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if in0_d3 <= 128 %}DEC LR9 1 ;;{% endif %}
pixel:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L {% if in0_d3 <= 128 %}; INC LR9 1{% endif %} ;;
    MULT.RC.VE LR1 LR5 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; INC LR8 1 ; INC LR7 {{ cb }} {% if in0_d3 <= 128 %}; BLT.S LR8 LR12 pixel{% endif %} ;;
    {% if in0_d3 > 128 %}
    INC LR9 1 ;;
    BNE LR9 LR13 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR9 CR0 ;;
no_store:
    BLT.S LR8 LR12 pixel ;;
    {% endif %}
    {% if in0_d3 % 128 != 0 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    {% elif in0_d3 <= 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    {% endif %}
    INC LR4 1 ; INC LR5 1 ;;
    BNE LR5 LR13 next_channel ;;
    SET LR5 CR0 ; INC LR6 1 ;;
next_channel:
    BLT.S LR4 {{ cr.channels }} channel ;;
    {% for n in range(0, in0_d3 * cb, 255) %}
    INC LR3 {{ [255, in0_d3 * cb - n] | min }} ;;
    {% endfor %}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.rows }} row ;;
    HALT ;;
