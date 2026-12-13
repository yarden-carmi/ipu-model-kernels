{% if broadcast == 'row' and in0_d2 == 1 and in0_d3 == 128 and in1_d3 == 128 and in0_d0 * in0_d1 <= 32 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
{% for i in range(in0_d0 * in0_d1) %}
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if not loop.last %}; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4{% endif %} ;;
{% endfor %}
    HALT ;;
{% elif broadcast == 'row' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
row_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 LR10 row_continue ;;
    SET LR1 CR0 ;;
row_continue:
    BLT.S LR3 LR11 row_loop ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; DEC LR1 1 ;;
col_channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR7 LR6 ; SET LR8 CR0 ;;
col_height:
    SET LR9 CR0 ; SET LR2 LR7 ;;
    DEC LR2 1 ;;
{% if in0_d3 > 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
col_chunk:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 LR15 col_chunk ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ADD LR7 LR7 LR12 ; INC LR8 1 ;;
    BLT.S LR8 LR13 col_height ;;
    ADD LR6 LR6 LR10 ; INC LR4 1 ;;
    BLT.S LR4 LR14 col_channel ;;
    HALT ;;
{% endif %}
