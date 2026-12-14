    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR13 1 ;;
    DEC LR3 1 ;;
group:
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for i in range((in0_d2 + 127) // 128) %}
{% if loop.first %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 {% if not loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if loop.last %}; INC LR2 1 ; BLT.S LR2 LR13 group{% endif %} ;;
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
{% if (in0_d2 + 127) // 128 > 1 %}
    SET LR5 CR0 ;;
    INC LR5 {{ (in0_d2 + 127) // 128 - 2 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR5 chunk ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR13 group ;;
{% endif %}
    HALT ;;
