{% set blocks = (in0_d3 + 127) // 128 %}
{% set groups = (in0_d1 + 127) // 128 %}
{% set act = act_out0 | default('identity') %}
{% if in0_d2 == 1 and blocks == 1 and in0_d1 <= 32 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR1 CR0 ; DEC LR2 1 ; DEC LR5 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% for c in range(in0_d1) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR5 1{% if c + 1 < in0_d1 %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; DEC LR2 1 ;;
{% for g in range(groups) %}
    SET LR5 CR0 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    SET LR4 CR0 ;;
channel_{{ g }}:
    SET LR1 LR6 ; SET LR3 CR0 ;;
row_{{ g }}:
{% if blocks <= 32 %}
{% for x in range(blocks) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail if x == blocks - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR7 CR0 ;;
block_{{ g }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.block_end }} block_{{ g }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endif %}
    ADD LR1 LR1 {{ cr.row_skip }} ; INC LR3 1 ; BLT.S LR3 {{ cr.row_end }} row_{{ g }} ;;
    ADD LR6 LR6 {{ cr.blocks }} ; INC LR5 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.channel_end if g == groups - 1 else cr.group_end }} channel_{{ g }} ;;
    INC LR8 1 ;;
{% endfor %}
    HALT ;;
{% endif %}
