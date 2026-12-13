    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR4 CR0 {% if (in0_d1 + 127) // 128 <= 32 %}; DEC LR0 1{% endif %} ;;
pixel:
    SET LR3 CR0 ;;
{% if (in0_d1 + 127) // 128 <= 32 %}
    DEC LR3 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR0 1 ;;
{% for b in range((in0_d1 + 127) // 128) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR0 1{% endif %} ;;
{% endfor %}
{% else %}
block:
{% if in0_d1 > 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.blocks }} block ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ;;
{% endif %}
    INC LR2 1 ; BLT.S LR2 {{ cr.pixels }} pixel ;;
    HALT ;;
