    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale_input }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if in0_d1 <= 32 %}
    SET LR3 CR0 ; DEC LR1 1 ;;
outer:
    SET LR4 CR0 ;;
{% if in0_d2 // 4 > 0 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if in0_d2 // 4 > 1 %}
packed:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR4 {{ cr.fullgroup_last }} packed ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
{% endif %}
{% if in0_d2 % 4 > 0 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} outer ;;
    HALT ;;
{% elif in0_d2 == 2 and in0_d1 % 128 == 0 %}
    SET LR3 CR0 ; DEC LR1 1 ;;
group:
{% for j in range(4 * (in0_d1 // 128)) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if j < 2 * (in0_d1 // 128) %}{{ cr.full }}{% else %}{{ cr.empty }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
{% else %}
{% if in0_d0 * in0_d3 * ((in0_d2 + 3) // 4) * ((in0_d1 * 4 + 127) // 128) > 1 %}
    DEC LR1 1 ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 {{ cr.last }} row ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    HALT ;;
{% endif %}
