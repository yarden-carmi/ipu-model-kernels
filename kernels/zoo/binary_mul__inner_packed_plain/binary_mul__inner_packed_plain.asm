{% if broadcast == 'none' %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
loop_none:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ; BLT.S LR2 {{ cr.packed_rows }} loop_none ;;
    HALT ;;
{% elif broadcast == 'row' and in0_d3 == 128 and in0_d2 > 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
row_channel:
    SET LR1 CR0 ;;
row_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 LR11 row_loop ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.last_block }} row_channel ;;
    HALT ;;
{% elif broadcast == 'row' and in0_d2 == 1 and in0_d3 == 128 and in0_d1 <= 32 %}
{% macro fastrow(next) %}
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR0 1 {% if next %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
fast_batch:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
{% for c in range(in0_d1) %}
    {{ fastrow(not loop.last) }}
{% endfor %}
{% if in0_d0 > 1 %}
    INC LR3 1 ;;
    BLT.S LR3 LR12 fast_batch ;;
{% endif %}
    HALT ;;
{% else %}
    SET LR2 CR0 ; SET LR0 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR4 LR5 ; SET LR3 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR7 CR0 ;;
{% if broadcast == 'col' %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    INC LR4 1 ;;
{% endif %}
spatial:
    SET LR9 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ;;
    INC LR0 1 ;;
{% if broadcast == 'row' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    INC LR1 1 ;;
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 LR10 full_chunk ;;
{% if broadcast == 'row' %}
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    MULT.RC.VE LR15 LR15 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR7 1 ;;
    BLT.S LR7 LR11 spatial ;;
    INC LR3 1 ;;
{% if in0_d2 == 1 and in0_d3 == 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ;;
{% endif %}
    BLT.S LR3 {{ cr.channels }} channel ;;
    INC LR8 1 ;
{% if broadcast == 'col' %}    ADD LR5 LR5 {{ cr.channels }} ;{% endif %}
    ;;
    BLT.S LR8 LR12 batch ;;
    HALT ;;
full_chunk:
{% if broadcast == 'row' %}
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR9 LR10 chunk ;;
{% else %}
    MULT.RC.VE LR15 LR15 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR9 LR10 chunk ;;
{% endif %}
{% endif %}
